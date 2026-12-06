# The functions of the complete gate of the GUI Slider - gate_job.ps1 calls
# them. They work on the variables of the gate script: $work, $repo, $proof,
# $autoit, $branch and the rest.
# Keep this file in ASCII: Windows PowerShell reads a file without byte
# order mark as ANSI.

function Say($text) {
    [Console]::Out.WriteLine($text)
    Start-Sleep -Milliseconds 220
}

function Stop-Tree($procId) {
    foreach ($child in @(Get-CimInstance Win32_Process -Filter ("ParentProcessId=" + $procId))) { Stop-Tree $child.ProcessId }
    $p = Get-Process -Id $procId -ErrorAction SilentlyContinue
    if ($p) { try { $p.Kill() } catch {} }
}

function App-Lines {
    $lines = @()
    foreach ($proc in @(Get-CimInstance Win32_Process -Filter "Name='GUI-Slider.exe'")) {
        $where = "elsewhere"
        if ($proc.ExecutablePath -like ("*" + $leaf + "*")) { $where = "build folder" }
        $since = "?"
        if ($proc.CreationDate) { $since = $proc.CreationDate.ToString("HH:mm:ss") }
        $lines += ("pid " + $proc.ProcessId + " since " + $since + " parent " + $proc.ParentProcessId + " " + $where)
    }
    if ($lines.Count -eq 0) { return @("no app process") }
    return $lines
}

function Run-Step($tag, $file, $argLine, $dir, $seconds) {
    $out = Join-Path $work ($tag + ".out")
    $err = Join-Path $work ($tag + ".err")
    $script:TimedOut = $false
    $p = Start-Process -FilePath $file -ArgumentList $argLine -WorkingDirectory $dir -NoNewWindow -PassThru -RedirectStandardOutput $out -RedirectStandardError $err
    if (-not $p) {
        Say ("[error] " + $tag + " did not start")
        return -1
    }
    $null = $p.Handle
    $watch = [Diagnostics.Stopwatch]::StartNew()
    while ($true) {
        if ($p.WaitForExit(5000)) { break }
        $now = App-Lines
        if (($now -join [char]10) -ne ($script:Apps -join [char]10)) {
            $script:Apps = $now
            foreach ($line in $now) { Say ("[app] " + $line) }
        }
        Say ("[heartbeat] " + $tag + " " + [int]$watch.Elapsed.TotalSeconds + " s")
        if ($watch.Elapsed.TotalSeconds -gt $seconds) {
            Stop-Tree $p.Id
            $script:TimedOut = $true
            Say ("[timeout] " + $tag + " stopped after " + $seconds + " s")
            break
        }
    }
    [void]$p.WaitForExit(5000)
    Start-Sleep -Milliseconds 800
    return $p.ExitCode
}

function Clean($text) {
    $t = "" + $text
    if ($work) { $t = $t.Replace($work, "<work>") }
    if ($autoit) { $t = $t.Replace($autoit, "<autoit>") }
    $t = $t -replace '[A-Za-z]:\\[^\s"]*', "<path>"
    $t = $t -replace '\\\\[^\s"]*', "<unc>"
    return $t
}

function Out-Lines($tag) {
    return @(Get-Content (Join-Path $work ($tag + ".out")) -ErrorAction SilentlyContinue)
}

function Has-Line($tag, $pattern) {
    foreach ($raw in (Out-Lines $tag)) {
        if ($raw -match $pattern) { return $true }
    }
    return $false
}

# Shows every line, or with many lines the first and the last ones - the last
# line of a script is the one that says how it ended. Returns how many.
function Say-Many($lines, $max) {
    $lines = @($lines)
    if ($max -le 0) { return 0 }
    if ($lines.Count -le $max) {
        foreach ($line in $lines) { Say $line }
        return $lines.Count
    }
    $head = [int]($max * 0.4)
    foreach ($line in @($lines | Select-Object -First $head)) { Say $line }
    Say ("... " + ($lines.Count - $max) + " lines in between")
    foreach ($line in @($lines | Select-Object -Last ($max - $head))) { Say $line }
    return $max
}

# Counts [PASS]/[FAIL]/[ERROR]/[SKIP] and returns them as pass/fail/error/skip.
# The lines that decide come first, then [info], then the lines of $pattern.
function Show-Digest($tag, $pattern, $infoMax = 40) {
    $count = @(0, 0, 0, 0)
    $must = @()
    $info = @()
    $rest = @()
    foreach ($raw in (Out-Lines $tag)) {
        $line = Clean $raw
        if ($line -match "^\[PASS\]") { $count[0]++ }
        if ($line -match "^\[FAIL\]") { $count[1]++; $must += $line }
        if ($line -match "^\[ERROR\]") { $count[2]++; $must += $line }
        if ($line -match "^\[SKIP\]") { $count[3]++; $must += $line }
        if ($line -match "==>|^! |^All \d+ check") { $must += $line }
        if ($line -match "^\[info\]") { $info += $line }
        if ($line -match $pattern) { $rest += $line }
    }
    $shown = (Say-Many $must 30) + (Say-Many $info $infoMax) + (Say-Many $rest 12)
    $hidden = $must.Count + $info.Count + $rest.Count - $shown
    if ($hidden -gt 0) { Say ("... " + $hidden + " lines of " + $tag + " not shown") }
    return ($count -join "/")
}

# The last lines of a step that did not end the way it had to.
function Show-Tail($tag, $number) {
    $lines = Out-Lines $tag
    Say ("TAIL: " + $tag + " has " + $lines.Count + " line(s), the last " + $number + ":")
    foreach ($raw in @($lines | Select-Object -Last $number)) { Say ("  " + (Clean $raw)) }
}

# Green: at least one check passed, nothing failed, no timeout, exit code 0,
# and the script reached its own last line. A run that crashed on the way is
# not green, how many [PASS] lines it printed before.
function Is-Green($tag, $digest, $code, $allowSkip) {
    $p = $digest.Split("/")
    $ok = ([int]$p[0] -gt 0 -and $p[1] -eq "0" -and $p[2] -eq "0" -and $code -eq 0 -and -not $script:TimedOut)
    if ($ok -and -not $allowSkip -and $p[3] -ne "0") { $ok = $false }
    if ($ok -and -not (Has-Line $tag "^All \d+ check\(s\) passed")) { $ok = $false }
    return $ok
}

# Red: at least one check failed, no timeout, exit code 1, the script reached
# its own last line, and a failed check names the expected reason.
function Is-Red($tag, $digest, $code, $pattern) {
    $p = $digest.Split("/")
    $ok = ([int]$p[1] -ge 1 -and $code -eq 1 -and -not $script:TimedOut)
    if ($ok -and -not (Has-Line $tag "^\[ERROR\] \d+ of \d+ check\(s\) failed")) { $ok = $false }
    if ($ok -and -not (Has-Line $tag $pattern)) { $ok = $false }
    return $ok
}

function Copy-Shots($filter) {
    New-Item -ItemType Directory -Force -Path $shots | Out-Null
    $n = 0
    foreach ($png in @(Get-ChildItem $proof -Filter $filter -ErrorAction SilentlyContinue)) {
        Copy-Item $png.FullName (Join-Path $shots $png.Name) -Force
        $n++
    }
    Say ("IMAGES: " + $n + " " + $filter + " copied")
}

function Push-Shots($message) {
    if ($branch -notlike "fleet/*") {
        $script:Push = $script:Push + " skipped"
        Say ("PUSH: skipped - proof images go to a job branch only, not to " + $branch)
        return
    }
    $result = "nothing to commit"
    Push-Location $repo
    git add -A docs/screenshots 2>&1 | Out-Null
    if (@(git status --short docs/screenshots).Count -gt 0) {
        $result = "failed"
        git -c ("user.name=" + $name) -c ("user.email=" + $mail) commit -q -s -m $message 2>&1 | Out-Null
        git push -q origin $branch 2>&1 | Out-Null
        if ($LASTEXITCODE -eq 0) { $result = "ok" } else { $script:Keep = $true }
    }
    Pop-Location
    $script:Push = $script:Push + " " + $result
    Say ("PUSH: " + $result + " - " + $message)
}

function Set-Mutation($rel, $before, $after) {
    $file = Join-Path $repo $rel
    $text = [System.IO.File]::ReadAllText($file, [System.Text.Encoding]::UTF8)
    if (-not $text.Contains($before)) {
        Say ("MUTATION-MISSING: " + $rel + " has no " + $before.Trim())
        return $false
    }
    [System.IO.File]::WriteAllText($file, $text.Replace($before, $after), (New-Object System.Text.UTF8Encoding($true)))
    return $true
}

function Undo-Mutation($rel) {
    git -C $repo checkout -q HEAD -- $rel
}

function Build-Exe($tag, $exe, $flag) {
    New-Item -ItemType Directory -Force -Path (Split-Path $exe) | Out-Null
    $buildArgs = '/In "' + (Join-Path $work "repo\src\main.au3") + '" /Out "' + $exe + '" /NoPack ' + $flag
    $null = Run-Step $tag $aut2exe $buildArgs $repo 120
    if (Test-Path $exe) {
        $head = [System.IO.File]::ReadAllBytes($exe)
        if ($head.Length -gt 64 -and [char]$head[0] -eq "M" -and [char]$head[1] -eq "Z") { return "ok" }
    }
    return "failed"
}

function Run-Smoke($tag, $exe) {
    Remove-Item (Join-Path $proof "exe-*.png") -Force -ErrorAction SilentlyContinue
    $code = Run-Step $tag $autoitExe ('/ErrorStdOut "' + $smokeScript + '" "' + $exe + '"') $tests 240
    $digest = Show-Digest $tag "^\[(log|text)\]"
    $green = Is-Green $tag $digest $code $true
    if (-not $green) { Show-Tail $tag 14 }
    return @{ Code = $code; Digest = $digest; Green = $green }
}

# A step that has to fail, and has to fail for one named reason.
function Red-Run($tag, $file, $argLine, $seconds, $pattern) {
    $code = Run-Step $tag $autoitExe ('/ErrorStdOut "' + $file + '" ' + $argLine) $tests $seconds
    $digest = Show-Digest $tag "^\[pixel\]" 0
    if (Is-Red $tag $digest $code $pattern) { return ($digest + " exit " + $code + " right reason") }
    Show-Tail $tag 12
    return ($digest + " exit " + $code + " WRONG REASON")
}
