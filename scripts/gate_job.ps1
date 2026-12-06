# The complete gate of the GUI Slider, for a Windows machine with AutoIt and
# Python.
# It clones the branch, runs the offline check suite, the proof rendered and
# live, nine red runs (a change that has to turn the proof or the smoke red),
# the builds of both architectures with the smoke of each - and pushes the
# proof images to the job branch when they are strictly green.
#
#   powershell -ExecutionPolicy Bypass -File scripts\gate_job.ps1 -Branch fleet/job-<id>
#
# The gate always ends with exit code 0 and a FINAL line; whether it passed
# is what that line says. Only windows this gate started itself are put
# into images.
# Keep both files of the gate in ASCII: Windows PowerShell reads a file
# without byte order mark as ANSI.
param(
    [string]$branch = "",
    [string]$leaf = ""
)

try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}
. (Join-Path $PSScriptRoot "gate_lib.ps1")

$ErrorActionPreference = "Continue"
$env:GIT_TERMINAL_PROMPT = "0"
$env:GCM_INTERACTIVE = "never"
if ($branch -eq "") { Say "NO-BRANCH: the gate needs the branch: -Branch fleet/job-<id>"; exit 1 }
if ($leaf -eq "") { $leaf = "gui-slider-gate-" + (Get-Date -Format "yyyyMMdd-HHmmss") }
$work = Join-Path $env:TEMP $leaf
$repo = Join-Path $work "repo"
$tests = Join-Path $work "repo\tests"
$shots = Join-Path $work "repo\docs\screenshots"
$proof = Join-Path $tests "output\proof"
$appDir = Join-Path $work "smoke\app"
$redDir = Join-Path $work "smoke\red"
$script:Keep = $false
$script:TimedOut = $false
$script:Push = ""
$script:Apps = @()

Say "JOB: gate, proof, nine red runs, builds, exe smoke"
$stale = @(Get-CimInstance Win32_Process -Filter "Name='GUI-Slider.exe'" | Where-Object { $_.ExecutablePath -like "*\gui-slider-gate-*\*" })
Say ("STALE-GATE-APP: " + $stale.Count)
foreach ($proc in $stale) { Stop-Tree $proc.ProcessId }
if ($stale.Count -gt 0) { Start-Sleep -Seconds 2 }
New-Item -ItemType Directory -Force -Path $work | Out-Null
git clone --quiet --depth 30 --branch $branch "https://github.com/Ralle1976/AutoIt-GUI-Slider-MultiMonitor.git" $repo 2>&1 | Out-Null
if (-not (Test-Path (Join-Path $repo "src\main.au3"))) { Say "NO-CLONE"; Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue; exit 1 }
$git = git -C $repo log -1 --format=%h
Say ("GIT: " + $git + " " + (git -C $repo log -1 --format=%s))
$autoit = ""
foreach ($root in @(${env:ProgramFiles(x86)}, $env:ProgramFiles)) {
    if ($root -and (Test-Path (Join-Path $root "AutoIt3\AutoIt3.exe"))) { $autoit = Join-Path $root "AutoIt3"; break }
}
if ($autoit -eq "") { Say "NO-AUTOIT"; Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue; exit 1 }
$autoitExe = Join-Path $autoit "AutoIt3.exe"
$aut2exe = Join-Path $autoit "Aut2Exe\Aut2exe.exe"
# Python: on the path, or where its installer puts it - for this user, or
# for the machine. A worker started as a service has a path without the
# entries of the user.
$python = (Get-Command python -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
$pythonFrom = "the path"
if (-not $python) {
    $pythonFrom = "nowhere"
    $roots = @()
    if ($env:LOCALAPPDATA) { $roots += (Join-Path $env:LOCALAPPDATA "Programs\Python") }
    foreach ($root in @($env:ProgramFiles, ${env:ProgramFiles(x86)})) { if ($root) { $roots += $root } }
    $installs = @()
    foreach ($root in $roots) { $installs += @(Get-ChildItem $root -Directory -Filter "Python3*" -ErrorAction SilentlyContinue | Sort-Object Name) }
    foreach ($dir in $installs) {
        $candidate = Join-Path $dir.FullName "python.exe"
        if (Test-Path $candidate) { $python = $candidate; $pythonFrom = "an install folder of this user or the machine" }
    }
}
if (-not $python) { Say "NO-PYTHON: neither on the path nor in an install folder"; Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue; exit 1 }
Say ("PYTHON: found through " + $pythonFrom + ", " + (Clean ((& $python --version 2>&1) -join " ")))
$name = git -C $repo log -1 --format=%an
$mail = git -C $repo log -1 --format=%ae
Say ("AUTOIT: " + (Get-Item $autoitExe).VersionInfo.ProductVersion)

# The UDFs and the constant the new code relies on, as the installed AutoIt has them
$udfPattern = "^Func _GDIPlus_(GraphicsSetClipRect|GraphicsResetClip|MatrixCreate|MatrixScale|GraphicsSetTransform|MatrixDispose|GraphicsMeasureString|ImageGetWidth|ImageGetHeight|BitmapCreateFromGraphics|ImageGetGraphicsContext|GraphicsCreateFromHDC)\("
$udfLines = @(Get-Content (Join-Path $autoit "Include\GDIPlus.au3"))
$udfFound = @($udfLines | Where-Object { $_ -match $udfPattern })
foreach ($line in $udfFound) { Say ("UDF: " + $line.Trim()) }
Say ("UDF-SIGNATURES: " + $udfFound.Count + " of 11 found")
$udfBody = $false
for ($i = 0; $i -lt $udfLines.Count; $i++) {
    if ($udfLines[$i] -match "^Func _GDIPlus_GraphicsMeasureString\(") {
        $udfBody = $true
        $end = [Math]::Min($i + 7, $udfLines.Count - 1)
        foreach ($line in $udfLines[$i..$end]) { Say ("UDF-BODY: " + $line.Trim()) }
        break
    }
}
if (-not $udfBody) { Say "UDF-BODY: _GDIPlus_GraphicsMeasureString not found" }
foreach ($hit in @(Select-String -Path (Join-Path $autoit "Include\WindowsConstants.au3") -Pattern 'Const \$WM_ERASEBKGND')) { Say ("CONST: " + $hit.Line.Trim()) }

$code = Run-Step "gate" $python "scripts/run_checks.py" $repo 300
$gateLines = Out-Lines "gate"
$gateText = $gateLines -join [char]10
$clean = "?/?"
if ($gateText -match "(\d+)/(\d+) file\(s\) clean") { $clean = $Matches[1] + "/" + $Matches[2] }
$testsOk = "?/?"
if ($gateText -match "(\d+)/(\d+) test script\(s\) passed") { $testsOk = $Matches[1] + "/" + $Matches[2] }
$verdict = "no verdict, exit " + $code
if ($gateText -match "Gate (PASSED|FAILED): (\d+)/(\d+) check") { $verdict = $Matches[1] + " " + $Matches[2] + "/" + $Matches[3] }
Say ("GATE: " + $verdict + ", au3check " + $clean + ", test scripts " + $testsOk)
$shown = 0
foreach ($raw in $gateLines) {
    $line = Clean $raw
    if ($line -match "^\[(PASS|FAIL)\]|file\(s\) clean|test script\(s\) passed|offline suite|findings|compiled for|\[FAIL\]|\[ERROR\]|timed out|exit code|: (error|warning)") {
        $shown++
        if ($shown -le 60) { Say $line }
    }
}
if ($shown -gt 60) { Say ("... " + ($shown - 60) + " more gate lines not shown") }
$errLines = @(Get-Content (Join-Path $work "gate.err") -ErrorAction SilentlyContinue | ForEach-Object { Clean $_ } | Where-Object { $_.Trim() -ne "" })
Say ("GATE-STDERR: " + $errLines.Count + " line(s)")
foreach ($line in @($errLines | Select-Object -First 8)) { Say ("  " + $line) }

# The proof: rendered off screen, then on the real desk of a DPI-aware process
$proofScript = Join-Path $tests "capture_proof.au3"
$smokeScript = Join-Path $tests "exe_smoke.au3"
$draw = "src\modules\VisualizationDraw.au3"
$code = Run-Step "render" $autoitExe ('/ErrorStdOut "' + $proofScript + '"') $tests 150
$render = Show-Digest "render" "^\[(pixel|text|log)\]"
$renderOk = Is-Green "render" $render $code $false
if (-not $renderOk) { Show-Tail "render" 12; $script:Keep = $true }
$code = Run-Step "live" $autoitExe ('/ErrorStdOut "' + $proofScript + '" live') $tests 150
$live = Show-Digest "live" "^\[(pixel|text|log)\]"
$liveOk = Is-Green "live" $live $code $false
if (-not $liveOk) { Show-Tail "live" 14; $script:Keep = $true }
if ($renderOk -and $liveOk) {
    Copy-Shots "*.png"
    Push-Shots "docs: proof images of the gate run"
} else {
    Say "IMAGES: proof images not copied - render or live is not strictly green"
}

# Red run 1: the monitors are not drawn - the rendered proof has to say so
$red = "skipped"
if (Set-Mutation $draw "    _DrawMonitors()" "    ; _DrawMonitors()") {
    $red = Red-Run "red-draw" $proofScript "" 150 "^\[FAIL\] (monitor \d+|the marker of the window|the frame of the window)"
    Undo-Mutation $draw
} else { $script:Keep = $true }
Say ("RED-DRAW: " + $red + " (the monitors are not drawn, render)")

# Red run 2: every font of the visualizer twice the size the layout planned -
# what a font in points did at 200 % display scaling. A point is 4/3 of a
# pixel at 100 %, so the unit alone changes nothing on a machine at 100 %:
# the size is doubled here, at any display scaling.
$redfont = "skipped"
if (Set-Mutation $draw '"float", $iPoints * 4 / 3, "int", $iStyle, "int", 2, "handle*", 0)' '"float", $iPoints * 8 / 3, "int", $iStyle, "int", 2, "handle*", 0)') {
    $redfont = Red-Run "red-font" $proofScript "live" 150 "^\[FAIL\] live: (the title|the subtitle|the hint line|the legend of monitor \d+) fits its"
    Undo-Mutation $draw
} else { $script:Keep = $true }
Say ("RED-FONT: " + $redfont + " (every font twice its planned size, live)")

# The compiled app: both architectures, built clean, smoked green
$build = ""
$smoke = ""
foreach ($b in @(@{ Arch = "x64"; Flag = "/x64" }, @{ Arch = "x86"; Flag = "/x86" })) {
    $exe = Join-Path $appDir ($b.Arch + "\GUI-Slider.exe")
    $built = Build-Exe ("build-" + $b.Arch) $exe $b.Flag
    $build = $build + " " + $b.Arch + " " + $built
    if ($built -ne "ok") { $smoke = $smoke + " | " + $b.Arch + " not built"; continue }
    $r = Run-Smoke ("smoke-" + $b.Arch) $exe
    $note = " NOT GREEN"
    if ($r.Green) { $note = " green" }
    $smoke = $smoke + " | " + $b.Arch + " " + $r.Digest + " exit " + $r.Code + $note
    if ($r.Green -and $b.Arch -eq "x64") {
        Copy-Shots "exe-*.png"
        Push-Shots "docs: images of the compiled app"
    }
}

# Red run 3: the windows of the app at half their size, their fonts unchanged.
# The bug this stands for - sizes that do not grow with the display scaling -
# is a scale of 1, the right size on a machine at 100 %; so the factor is
# halved here, at any display scaling. The live proof measures the texts of
# the dialog and of the main window in its own process and has to say so.
# The smoke does not measure them: measured across processes in a gate, they
# proved nothing (control_text.au3).
$redgui = "skipped"
if (Set-Mutation "src\modules\DpiAwareness.au3" '        If $iDpi > 0 Then Return $iDpi / $DPI_DEFAULT' '        If $iDpi > 0 Then Return $iDpi / $DPI_DEFAULT / 2') {
    $guiLive = Red-Run "red-gui-live" $proofScript "live" 150 "^\[FAIL\] live: the texts of the (config dialog|main window) fit their controls"
    Undo-Mutation "src\modules\DpiAwareness.au3"
    $redgui = "live " + $guiLive
} else { $script:Keep = $true }
Say ("RED-GUI: " + $redgui + " (windows at half their size, live)")

# Red run 4: the visualizer no longer draws its map into a request to draw
# itself again - the live proof asks the handler of the window in its own
# process, where nothing depends on timing, and has to say so
$redrepaint = "skipped"
$erase = '    _GDIPlus_GraphicsDrawImage($hGraphic, $g_hPresentBitmap, 0, 0)'
if (Set-Mutation "src\modules\Visualization.au3" $erase ('    ; ' + $erase.Trim())) {
    $redrepaint = Red-Run "red-repaint-live" $proofScript "live" 150 "^\[FAIL\] live: asked to draw itself again, the visualizer draws the map into the request"
    Undo-Mutation "src\modules\Visualization.au3"
} else { $script:Keep = $true }
Say ("RED-REPAINT: " + $redrepaint + " (the handler draws nothing, live)")

# Red run 5: the visualizer paints nothing on its window, neither in the
# main loop nor on a request - the image of the compiled app has to stay
# without the map, whatever PrintWindow makes of the window
$redpaint = "skipped"
$copy = '    _GDIPlus_GraphicsDrawImage($g_hGraphics, $g_hPresentBitmap, 0, 0)'
$hook = '    GUIRegisterMsg($WM_ERASEBKGND, "_OnVisualizerEraseBkgnd")'
$copied = Set-Mutation $draw $copy ('    ; ' + $copy.Trim())
$hooked = Set-Mutation "src\modules\Visualization.au3" $hook ('    ; ' + $hook.Trim())
if ($copied -and $hooked) {
    $exe = Join-Path $redDir "paint\GUI-Slider.exe"
    if ((Build-Exe "build-red-paint" $exe "/x64") -eq "ok") {
        $redpaint = Red-Run "red-paint-smoke" $smokeScript ('"' + $exe + '"') 240 "^\[FAIL\] exe-visualizer: the image shows the monitor map"
    } else { $redpaint = "not built" }
} else { $script:Keep = $true }
Undo-Mutation $draw
Undo-Mutation "src\modules\Visualization.au3"
Say ("RED-PAINT: " + $redpaint + " (the visualizer paints nothing, smoke)")

# Red run 6: the handler draws the back buffer again, as it did when an image
# of the compiled app showed a frame half drawn. Asked in the middle of a
# frame, the live proof has to say so
$redframe = "skipped"
$drawn = '    _GDIPlus_GraphicsDrawImage($hGraphic, $g_hPresentBitmap, 0, 0)'
if (Set-Mutation "src\modules\Visualization.au3" $drawn '    _GDIPlus_GraphicsDrawImage($hGraphic, $g_hBitmap, 0, 0)') {
    $redframe = Red-Run "red-frame-live" $proofScript "live" 150 "^\[FAIL\] live: asked to draw itself again in the middle of a frame"
    Undo-Mutation "src\modules\Visualization.au3"
} else { $script:Keep = $true }
Say ("RED-FRAME: " + $redframe + " (the handler draws the back buffer, live)")

# Red run 7: the main window names a monitor one number off the number the
# map draws on it - what counting the monitors from the left did on a desk
# whose first monitor does not stand on the left. The live proof builds the
# main window in its own process and reads the text of its label
$rednumber = "skipped"
$numbered = '    Local $sName = "Monitor " & $iMonitor'
if (Set-Mutation "src\modules\MonitorDetection.au3" $numbered '    Local $sName = "Monitor " & ($iMonitor + 1)') {
    $rednumber = Red-Run "red-number-live" $proofScript "live" 150 "^\[FAIL\] live: the main window numbers the monitor as the map does"
    Undo-Mutation "src\modules\MonitorDetection.au3"
} else { $script:Keep = $true }
Say ("RED-NUMBER: " + $rednumber + " (the main window numbers the monitors one off, live)")

# Red run 8: three buttons of the main window lie outside the window. The
# live proof measures whether the texts of the main window fit, and they
# still do; the smoke reads the image of the compiled app for its five
# buttons and has to say so
$redbuttons = "skipped"
if (Set-Mutation "src\modules\MainWindow.au3" '_MainGuiButton(6, "Center", ($g_iGUIWidth - 100) / 2, 190, 100, 30)' '_MainGuiButton(6, "Center", ($g_iGUIWidth - 100) / 2, 390, 100, 30)') {
    $exe = Join-Path $redDir "buttons\GUI-Slider.exe"
    if ((Build-Exe "build-red-buttons" $exe "/x64") -eq "ok") {
        $redbuttons = Red-Run "red-buttons-smoke" $smokeScript ('"' + $exe + '"') 240 "^\[FAIL\] exe-main: the image shows the buttons of the main window"
    } else { $redbuttons = "not built" }
} else { $script:Keep = $true }
Undo-Mutation "src\modules\MainWindow.au3"
Say ("RED-BUTTONS: " + $redbuttons + " (three buttons outside the window, smoke)")

# Red run 9: the visualizer draws a frame at every update again, as it did
# while the compiled app cost 5 to 7 per cent of one core at rest. The live
# proof puts a colour into both bitmaps that no frame draws - it has to be
# drawn away - and the smoke measures the compiled app for ten seconds. The
# smoke gets the limit of 1 per cent for this run: the build cost 2.8 per
# cent of one core in one gate and 7.3 in another, and the first was 0.8
# points from passing at 2
$redrest = "skipped"
$compared = '    If $sFrame = $g_sVisualFrameDrawn Then Return'
if (Set-Mutation "src\modules\Visualization.au3" $compared ('    ; ' + $compared.Trim())) {
    $restLive = Red-Run "red-rest-live" $proofScript "live" 150 "^\[FAIL\] live: at rest, \d+ updates draw no frame"
    $exe = Join-Path $redDir "rest\GUI-Slider.exe"
    if ((Build-Exe "build-red-rest" $exe "/x64") -eq "ok") {
        $restSmoke = Red-Run "red-rest-smoke" $smokeScript ('"' + $exe + '" 1') 240 "^\[FAIL\] the app at rest costs at most 1 % of one core"
        # What the old behaviour costs, measured: the digest of a red run shows no [info]
        foreach ($raw in (Out-Lines "red-rest-smoke")) {
            if ($raw -match "^\[info\] idle:") { Say ("RED-REST-IDLE: " + (Clean $raw)) }
        }
    } else { $restSmoke = "not built" }
    Undo-Mutation "src\modules\Visualization.au3"
    $redrest = "live " + $restLive + " | smoke " + $restSmoke
} else { $script:Keep = $true }
Say ("RED-REST: " + $redrest + " (a frame at every update, live and smoke)")

# Red run 10: the status line of the main window says nothing. The smoke
# reads the image of the compiled app for the green of the line and has to
# say so; it had looked for the buttons only, and an image with every
# button and no status line passed
$redstatus = "skipped"
if (Set-Mutation "src\modules\GUIControl.au3" '    _UpdateStatus("Bereit", 0x00FF00)' '    _UpdateStatus("", 0x00FF00)') {
    $exe = Join-Path $redDir "status\GUI-Slider.exe"
    if ((Build-Exe "build-red-status" $exe "/x64") -eq "ok") {
        $redstatus = Red-Run "red-status-smoke" $smokeScript ('"' + $exe + '"') 240 "^\[FAIL\] exe-main: the image shows the status line of the main window"
    } else { $redstatus = "not built" }
} else { $script:Keep = $true }
Undo-Mutation "src\modules\GUIControl.au3"
Say ("RED-STATUS: " + $redstatus + " (the status line says nothing, smoke)")

$restored = @(git -C $repo status --short).Count
Say ("RESTORED: " + $restored)
Start-Sleep -Seconds 6
$left = @(Get-CimInstance Win32_Process | Where-Object { $_.ExecutablePath -like ("*" + $leaf + "*") })
Say ("LEFT: " + $left.Count + " process(es) of this job still running")
foreach ($proc in $left) { Stop-Tree $proc.ProcessId }
$removed = $true
if ($script:Keep) {
    $removed = $false
    Say ("WORK KEPT: " + $leaf)
} else {
    Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
    if (Test-Path $work) { $removed = $false }
}
if ($script:Push -eq "") { $script:Push = "none" }
Say ("FINAL: git " + $git + " | gate " + $verdict + " au3check " + $clean + " tests " + $testsOk + " | render " + $render + $(if ($renderOk) { " green" } else { " NOT GREEN" }) + " | live " + $live + $(if ($liveOk) { " green" } else { " NOT GREEN" }) + " | red-draw " + $red + " | red-font " + $redfont + " | build " + $build + " | smoke " + $smoke + " | red-gui " + $redgui + " | red-repaint " + $redrepaint + " | red-frame " + $redframe + " | red-number " + $rednumber + " | red-buttons " + $redbuttons + " | red-paint " + $redpaint + " | red-rest " + $redrest + " | red-status " + $redstatus + " | restored " + $restored + " | push " + $script:Push + " | stale-app " + $stale.Count + " left " + $left.Count + " work-removed " + $removed)
exit 0
