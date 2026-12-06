#cs ----------------------------------------------------------------------------
 Helpers of the smoke test: processes, windows and clicks

 Starts and ends the copy of the app the smoke started - by its process
 handle, nothing else -, finds the windows of a process, clicks into them,
 asks them to close and reads what a process costs while nothing moves. No
 wait here runs without an end: a hung copy of the app must not hang the
 smoke.

 Used by exe_smoke.au3 and smoke_capture.au3.
#ce ----------------------------------------------------------------------------

#include-once
#include <WinAPI.au3>

Global Const $SMOKE_CLOSE = 0x0010               ; WM_CLOSE
Global Const $SMOKE_RIGHT_BUTTON = "►"
Global Const $SMOKE_CLICK = 0x00F5               ; BM_CLICK
Global Const $SMOKE_CLICK_FLAGS = 3              ; SMTO_BLOCK | SMTO_ABORTIFHUNG
Global Const $SMOKE_CLICK_TIMEOUT = 8000
Global Const $SMOKE_EXECUTE_MASK = 0x0140        ; SEE_MASK_NOCLOSEPROCESS | SEE_MASK_NOASYNC
Global Const $SMOKE_EXECUTE_INFO = "dword cbSize; ulong fMask; hwnd hwnd; ptr lpVerb; ptr lpFile;" & _
                                    "ptr lpParameters; ptr lpDirectory; int nShow; ptr hInstApp;" & _
                                    "ptr lpIDList; ptr lpClass; ptr hkeyClass; dword dwHotKey;" & _
                                    "ptr hIconMonitor; ptr hProcess"
Global Const $SMOKE_ENDED = 0                    ; WAIT_OBJECT_0
Global Const $SMOKE_QUERY_LIMITED = 0x1000       ; PROCESS_QUERY_LIMITED_INFORMATION
Global Const $SMOKE_SYSCOMMAND = 0x0112
Global Const $SMOKE_SC_CLOSE = 0xF060
Global Const $SMOKE_PROBE_TIMEOUT = 2000
Global Const $SMOKE_POST_CLOSE = "WM_CLOSE"     ; what WinClose() and taskkill send
Global Const $SMOKE_SYSTEM_CLOSE = "SC_CLOSE"   ; what Alt+F4 and the window menu send
; The tail of the app's log line for a close. Only ASCII: the app may write
; its log in ANSI or in UTF-8, and this part reads the same in both.
Global Const $SMOKE_CLOSE_LOG = " der GUI angefordert"
Global Const $SMOKE_THREAD_INFO = "dword cbSize; dword flags; hwnd hwndActive; hwnd hwndFocus; " & _
                                  "hwnd hwndCapture; hwnd hwndMenuOwner; hwnd hwndMoveSize; " & _
                                  "hwnd hwndCaret; long rcRect[4]"

; Starts an exe and returns the handle of its process, or nothing when
; Windows did not start it.
Func _SmokeStart($sExe)
    Local $tFile = DllStructCreate("wchar path[" & (StringLen($sExe) + 1) & "]")
    DllStructSetData($tFile, "path", $sExe)
    Local $tInfo = DllStructCreate($SMOKE_EXECUTE_INFO)
    DllStructSetData($tInfo, "cbSize", DllStructGetSize($tInfo))
    DllStructSetData($tInfo, "fMask", $SMOKE_EXECUTE_MASK)
    DllStructSetData($tInfo, "lpFile", DllStructGetPtr($tFile))
    DllStructSetData($tInfo, "nShow", 1)     ; SW_SHOWNORMAL

    Local $aDone = DllCall("shell32.dll", "int", "ShellExecuteExW", "ptr", DllStructGetPtr($tInfo))
    If @error Then Return 0
    If $aDone[0] = 0 Then Return 0
    Return DllStructGetData($tInfo, "hProcess")
EndFunc

; Id of the process behind a handle; 0 when Windows does not tell.
Func _SmokeProcessId($hProcess)
    Local $aId = DllCall("kernel32.dll", "dword", "GetProcessId", "handle", $hProcess)
    If @error Then Return 0
    Return $aId[0]
EndFunc

; Waits for the process behind a handle to end: $SMOKE_ENDED when it did,
; 258 when it still ran when the time was over, -1 when Windows did not wait.
Func _SmokeWaitEnded($hProcess, $iMilliseconds)
    Local $aWait = DllCall("kernel32.dll", "dword", "WaitForSingleObject", "handle", $hProcess, _
                           "dword", $iMilliseconds)
    If @error Then Return -1
    Return $aWait[0]
EndFunc

; True while the process behind a handle runs.
Func _SmokeIsRunning($hProcess)
    Return _SmokeWaitEnded($hProcess, 0) = 258
EndFunc

; Ends the process behind a handle when it still runs - the copy the smoke
; started, and nothing else. True when it is gone afterwards.
Func _SmokeEndApp($hProcess)
    If Not _SmokeIsRunning($hProcess) Then Return True

    Local $aEnded = DllCall("kernel32.dll", "int", "TerminateProcess", "handle", $hProcess, "uint", 0)
    If @error Then Return False
    If $aEnded[0] = 0 Then Return False
    Return _SmokeWaitEnded($hProcess, 3000) = $SMOKE_ENDED
EndFunc

; What a process costs while nothing moves: its processor time over $iCount
; slices of $iSliceMs, in milliseconds. The time that passed goes to $iWall
; and one value per slice to $aSlices - a steady burn and a single burst read
; differently. -1 when Windows does not tell.
Func _SmokeIdleMs($iPid, $iSliceMs, $iCount, ByRef $iWall, ByRef $aSlices)
    $iWall = 0
    Local $hProcess = _WinAPI_OpenProcess($SMOKE_QUERY_LIMITED, 0, $iPid)
    If $hProcess = 0 Then Return -1

    Local $iBefore = _SmokeProcessorMs($hProcess)
    If $iBefore < 0 Then
        _WinAPI_CloseHandle($hProcess)
        Return -1
    EndIf

    Local $aRead[$iCount]
    Local $iPrevious = $iBefore, $iNow = $iBefore
    Local $iTimer = TimerInit()
    For $i = 0 To $iCount - 1
        Sleep($iSliceMs)
        $iNow = _SmokeProcessorMs($hProcess)
        If $iNow < 0 Then ExitLoop
        $aRead[$i] = $iNow - $iPrevious
        $iPrevious = $iNow
    Next
    $iWall = TimerDiff($iTimer)
    _WinAPI_CloseHandle($hProcess)
    If $iNow < 0 Then Return -1

    $aSlices = $aRead
    Return $iNow - $iBefore
EndFunc

; The processor time of the process behind a handle so far, in milliseconds;
; -1 when Windows does not tell. Kernel and user time, of every thread.
Func _SmokeProcessorMs($hProcess)
    Local $aTimes = DllCall("kernel32.dll", "int", "GetProcessTimes", "handle", $hProcess, _
                            "int64*", 0, "int64*", 0, "int64*", 0, "int64*", 0)
    If @error Then Return -1
    If $aTimes[0] = 0 Then Return -1
    Return Int(($aTimes[4] + $aTimes[5]) / 10000)     ; the times count units of 100 nanoseconds
EndFunc

; The ids of the processes that run the exe file itself; the number of the
; processes that run a file of the same name elsewhere goes to $iOthers.
Func _SmokeCopies($sExe, ByRef $iOthers)
    Local $sCopies = ""
    $iOthers = 0
    Local $aList = ProcessList(StringTrimLeft($sExe, StringInStr($sExe, "\", 0, -1)))
    For $i = 1 To $aList[0][0]
        If _SmokeRunsExe($aList[$i][1], $sExe) Then
            $sCopies &= " " & $aList[$i][1]
        Else
            $iOthers += 1
        EndIf
    Next
    Return $sCopies
EndFunc

; True when a process runs this very file. Both paths go through their long
; form, and the full path decides: a copy the user runs from a folder with
; a like name is not this build.
Func _SmokeRunsExe($iPid, $sExe)
    Local $hProcess = _WinAPI_OpenProcess($SMOKE_QUERY_LIMITED, 0, $iPid)
    If $hProcess = 0 Then Return False

    Local $sImage = _SmokeImageName($hProcess)
    Local $bSame = ($sImage <> "")
    If $bSame Then $bSame = (_SmokeLong($sImage) = _SmokeLong($sExe))
    _WinAPI_CloseHandle($hProcess)
    Return $bSame
EndFunc

; The path of the file a process runs, with its drive letter; nothing when
; Windows does not tell.
Func _SmokeImageName($hProcess)
    Local $tPath = DllStructCreate("wchar Text[1024]")
    Local $aQuery = DllCall("kernel32.dll", "int", "QueryFullProcessImageNameW", "handle", $hProcess, _
                            "dword", 0, "ptr", DllStructGetPtr($tPath), "dword*", 1024)
    If @error Then Return ""
    If $aQuery[0] = 0 Then Return ""
    Return DllStructGetData($tPath, "Text")
EndFunc

; The long form of a path, so a short form and a long one compare equal.
; The call goes to Windows by its name: no UDF of the standard includes
; carries it.
Func _SmokeLong($sPath)
    Local $tPath = DllStructCreate("wchar Text[1024]")
    Local $aLong = DllCall("kernel32.dll", "dword", "GetLongPathNameW", "wstr", $sPath, _
                           "ptr", DllStructGetPtr($tPath), "dword", 1024)
    If @error Then Return $sPath
    If $aLong[0] = 0 Then Return $sPath
    If $aLong[0] >= 1024 Then Return $sPath      ; longer than the buffer tells
    Return DllStructGetData($tPath, "Text")
EndFunc

; The visible window with a title that belongs to a process; 0 when there is none.
Func _SmokeWindow($sTitle, $iPid)
    Local $aList = WinList($sTitle)
    For $i = 1 To $aList[0][0]
        Local $hWnd = $aList[$i][1]
        If WinGetProcess($hWnd) = $iPid And BitAND(WinGetState($hWnd), 2) Then Return $hWnd
    Next
    Return 0
EndFunc

; The visible windows of a process as " [class] title;": " none" when it
; shows no window.
Func _SmokeWindows($iPid)
    Local $aList = WinList()
    Local $sWindows = ""
    For $i = 1 To $aList[0][0]
        Local $hWnd = $aList[$i][1]
        If WinGetProcess($hWnd) = $iPid Then
            If BitAND(WinGetState($hWnd), 2) Then
                $sWindows &= " [" & _WinAPI_GetClassName($hWnd) & "] " & $aList[$i][0] & ";"
            EndIf
        EndIf
    Next
    If $sWindows = "" Then Return " none"
    Return $sWindows
EndFunc

; True when the thread of a window answers. Calls into a hung window wait
; for good - PrintWindow does.
Func _SmokeAwake($hWnd)
    Local $aHung = DllCall("user32.dll", "int", "IsHungAppWindow", "hwnd", $hWnd)
    If @error Then Return True
    Return $aHung[0] = 0
EndFunc

; Clicks a button of another window. Nothing when the click reached the app;
; otherwise why it did not - the call ends either way.
Func _SmokeClick($hButton)
    If Not _SmokeAwake($hButton) Then Return "the button does not answer"
    Return _SmokeSend($hButton, $SMOKE_CLICK, 0, $SMOKE_CLICK_TIMEOUT)
EndFunc

; Sends a message to a window and waits for its answer, never longer than
; given. Nothing when the window took the message; otherwise why it did not.
Func _SmokeSend($hWnd, $iMsg, $iwParam, $iMilliseconds)
    Local $aSent = DllCall("user32.dll", "ulong_ptr", "SendMessageTimeoutW", "hwnd", $hWnd, _
                           "uint", $iMsg, "wparam", $iwParam, "lparam", 0, "uint", $SMOKE_CLICK_FLAGS, _
                           "uint", $iMilliseconds, "ulong_ptr*", 0)
    If @error Then Return "Windows did not take the message"
    If $aSent[0] = 0 Then Return "the window took no message within " & $iMilliseconds & " ms"
    Return ""
EndFunc

; "yes" or "no"
Func _SmokeYesNo($b)
    If $b Then Return "yes"
    Return "no"
EndFunc

; One line on how the thread of a window is doing: whether Windows counts
; it as hung, whether it takes a message (WM_NULL asks for nothing), and
; whether it is inside a move, a size or a menu.
Func _SmokeThreadState($hWnd)
    Local $sState = "hung=unknown"
    Local $aHung = DllCall("user32.dll", "int", "IsHungAppWindow", "hwnd", $hWnd)
    If Not @error Then $sState = "hung=" & $aHung[0]

    Local $sAnswer = "unknown"
    Local $sWhy = _SmokeSend($hWnd, 0, 0, $SMOKE_PROBE_TIMEOUT)
    If $sWhy = "" Then
        $sAnswer = "yes"
    ElseIf StringInStr($sWhy, "within") Then
        $sAnswer = "no"
    EndIf
    $sState &= ", takes a message: " & $sAnswer

    Local $tInfo = DllStructCreate($SMOKE_THREAD_INFO)
    DllStructSetData($tInfo, "cbSize", DllStructGetSize($tInfo))
    Local $aThread = DllCall("user32.dll", "dword", "GetWindowThreadProcessId", "hwnd", $hWnd, "dword*", 0)
    If @error Then Return $sState
    Local $aInfo = DllCall("user32.dll", "int", "GetGUIThreadInfo", "dword", $aThread[0], _
                           "ptr", DllStructGetPtr($tInfo))
    If @error Then Return $sState & ", thread info: none"
    If $aInfo[0] = 0 Then Return $sState & ", thread info: none"

    ; GUI_INMOVESIZE = 2, GUI_INMENUMODE = 4, GUI_POPUPMENUMODE = 0x10
    Local $iFlags = DllStructGetData($tInfo, "flags")
    $sState &= ", flags " & $iFlags & ", moving: " & _SmokeYesNo(BitAND($iFlags, 2)) & _
               ", menu: " & _SmokeYesNo(BitAND($iFlags, 0x14)) & _
               ", capture: " & _SmokeYesNo(DllStructGetData($tInfo, "hwndCapture") <> 0)
    Return $sState
EndFunc

; Asks a window to close itself and does not wait for it. Nothing when the
; request was posted; otherwise why it was not.
Func _SmokeClose($hWnd)
    Local $aPosted = DllCall("user32.dll", "int", "PostMessageW", "hwnd", $hWnd, _
                             "uint", $SMOKE_CLOSE, "ptr", 0, "ptr", 0)
    If @error Then Return "Windows did not take the close request"
    If $aPosted[0] = 0 Then Return "the close request was not posted"
    Return ""
EndFunc

; Sends a window one of the two requests another program can send to close
; it. Nothing when the request went out; otherwise why it did not.
Func _SmokeAskClose($hWnd, $sRequest)
    If $sRequest = $SMOKE_SYSTEM_CLOSE Then
        ; answered before the app gets to end, so the call is a short one
        Return _SmokeSend($hWnd, $SMOKE_SYSCOMMAND, $SMOKE_SC_CLOSE, $SMOKE_PROBE_TIMEOUT)
    EndIf
    Return _SmokeClose($hWnd)
EndFunc

; The exit code of a process: 0 after the app ended by itself, 259 while it
; still runs, -1 when Windows does not tell.
Func _SmokeExitCode($hProcess)
    Local $aCode = DllCall("kernel32.dll", "int", "GetExitCodeProcess", "handle", $hProcess, _
                           "dword*", 0)
    If @error Then Return -1
    If $aCode[0] = 0 Then Return -1
    Return $aCode[2]
EndFunc

; How often the app logged a run of its close routine. The log lies next to
; the exe and grows from start to start.
Func _SmokeCloses($sExe)
    Local $sLog = StringLeft($sExe, StringInStr($sExe, "\", 0, -1) - 1) & "\logs\gui-slider.log"
    Local $sText = FileRead($sLog)
    If $sText = "" Then Return 0

    Local $iCount = 0
    While StringInStr($sText, $SMOKE_CLOSE_LOG, 0, $iCount + 1) > 0
        $iCount += 1
    WEnd
    Return $iCount
EndFunc

; True when an ended copy left exit code 0 and its close routine ran exactly
; once since $iClosesBefore. Prints what it found when not.
Func _SmokeClosedCleanly($hProcess, $iClosesBefore, $sExe)
    Local $iCode = _SmokeExitCode($hProcess)
    Local $iCloses = _SmokeCloses($sExe) - $iClosesBefore
    If $iCode = 0 And $iCloses = 1 Then Return True

    ConsoleWrite("[info] the end of the copy: exit code " & $iCode & _
                 ", runs of its close routine in the log: " & $iCloses & @CRLF)
    Return False
EndFunc

; Waits until no copy from the build folder runs - the app must be free to
; start again. Nothing then; otherwise the copies that are left.
Func _SmokeWaitFree($sExe)
    Local $iOthers = 0
    Local $iFree = 0
    Local $sCopies = _SmokeCopies($sExe, $iOthers)
    While $sCopies <> "" And $iFree < 20
        Sleep(250)
        $iFree += 1
        $sCopies = _SmokeCopies($sExe, $iOthers)
    WEnd
    Return $sCopies
EndFunc

; Prints what the app wrote to its log last - its way from the clicks to
; the close -, twelve lines at most and without any path in it.
Func _SmokeLog($sExe)
    Local $sLog = StringLeft($sExe, StringInStr($sExe, "\", 0, -1) - 1) & "\logs\gui-slider.log"
    Local $sText = FileRead($sLog)
    If $sText = "" Then Return

    Local $aLines = StringSplit(StringStripWS(StringStripCR($sText), 2), @LF)

    ; The first of the last twelve lines that say something
    Local $iFirst = $aLines[0]
    Local $iCount = 0
    While $iFirst >= 1 And $iCount < 12
        If $aLines[$iFirst] <> "" Then $iCount += 1
        $iFirst -= 1
    WEnd
    For $i = $iFirst + 1 To $aLines[0]
        If $aLines[$i] <> "" Then
            ConsoleWrite("[log] " & StringRegExpReplace($aLines[$i], "[A-Za-z]:\\.*", "<path>") & @CRLF)
        EndIf
    Next
EndFunc
