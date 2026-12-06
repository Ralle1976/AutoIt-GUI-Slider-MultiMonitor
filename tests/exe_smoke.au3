#cs ----------------------------------------------------------------------------
 Smoke test of the compiled app

 Starts a freshly built exe, waits for its windows, parks the slider window
 with a click on its right button and writes images of the app's windows to
 tests/output/proof/. The images come from PrintWindow: the content of a
 window, never the screen behind it.

 The smoke writes its own settings next to the exe and refuses to run when the
 exe has a settings file of its own - run it against a build in a temporary
 folder. While another copy of the app runs, the new one reports that and the
 smoke prints [SKIP].

Nothing but the copies the smoke started are moved or ended - the smoke
keeps each copy's process handle from its start, and no copy is left when
the smoke ends: left running, it would block every later start of the app.
Copies that were only started have to end with each of the two requests
another program can send - WM_CLOSE from WinClose() and taskkill, SC_CLOSE
from Alt+F4 and the window menu - and the close after the slides has to work
just the same. Every ended copy has to leave exit code 0 and one run of its
close routine in the log. When the app does not end, the smoke prints what
its windows and their threads show and what the app wrote to its log last,
and ends it anyway.

     exe_smoke.au3 <compiled exe>

 Exit code 1 and an [ERROR] line when a check fails.
#ce ----------------------------------------------------------------------------

#include "../src/modules/DpiAwareness.au3"
#include "assert.au3"
#include "smoke_tools.au3"
#include "smoke_capture.au3"

Global Const $SMOKE_VISUALIZER = "Anzeigeeinstellungen - GUI Slider"
Global Const $SMOKE_MAIN = "Multi-Monitor Slider"
Global Const $SMOKE_RUNNING = "Information"     ; the dialog of a second instance
Global Const $SMOKE_FAILED = "Fehler"           ; the dialog of a failed start
Global Const $SMOKE_CLOSE_TIMEOUT = 5000
Global Const $SMOKE_HOTKEYS[7] = ["SlideLeft", "SlideRight", "SlideUp", "SlideDown", _
                                  "ToggleSlide", "CenterWindow", "RecoverWindow"]

; Writes the settings the smoke needs next to a freshly built exe: nothing
; parks the window on its own, and the keys the app registers are on no
; keyboard - so the clicks here are the only thing that moves the window.
; Returns the path, or nothing when the exe has settings of its own.
Func _SmokeSettings($sExe)
    Local $sFolder = StringLeft($sExe, StringInStr($sExe, "\", 0, -1) - 1) & "\config"
    Local $sPath = $sFolder & "\settings.ini"
    If FileExists($sPath) Then Return ""

    DirCreate($sFolder)
    Local $sText = "[Behavior]" & @CRLF & "AutoSlideMode=0" & @CRLF & "DirectSlideMode=1" & @CRLF
    $sText &= "[Hotkeys]" & @CRLF
    For $i = 0 To UBound($SMOKE_HOTKEYS) - 1
        $sText &= $SMOKE_HOTKEYS[$i] & "=^!+#{F24}" & @CRLF
    Next
    If Not FileWrite($sPath, $sText) Then Return ""
    Return $sPath
EndFunc

; Removes the settings the smoke wrote; their folder goes with them.
Func _SmokeRemoveSettings($sPath)
    FileDelete($sPath)
    DirRemove(StringLeft($sPath, StringInStr($sPath, "\", 0, -1) - 1))
EndFunc

; Waits for the app to show where it got: 1 when its main window appeared
; (the visualizer opens before it), 2 when the app only reported that it
; already runs, 3 when it reported a failed start, 0 when nothing appeared.
Func _SmokeWait($iPid, $iSeconds)
    Local $iTimer = TimerInit()
    While TimerDiff($iTimer) < $iSeconds * 1000
        If _SmokeWindow($SMOKE_MAIN, $iPid) <> 0 Then Return 1
        If _SmokeWindow($SMOKE_RUNNING, $iPid) <> 0 Then Return 2
        If _SmokeWindow($SMOKE_FAILED, $iPid) <> 0 Then Return 3
        Sleep(250)
    WEnd
    Return 0
EndFunc

; What a dialog of the app says in one line; nothing when it shows no dialog.
Func _SmokeDialogText($iPid, $sTitle)
    Local $hDialog = _SmokeWindow($sTitle, $iPid)
    If $hDialog = 0 Then Return ""
    Return StringStripWS(WinGetText($hDialog), 6)
EndFunc

; Clicks the right button of the main window; True when the click reached it.
Func _SmokeClickRight($hMain)
    Local $aFound = DllCall("user32.dll", "hwnd", "FindWindowExW", "hwnd", $hMain, "hwnd", 0, _
                            "wstr", "Button", "wstr", $SMOKE_RIGHT_BUTTON)
    Local $hButton = 0
    If Not @error Then $hButton = $aFound[0]
    If Not _TCheck($hButton <> 0, "the right button of the app was found") Then Return False

    Local $sWhy = _SmokeClick($hButton)
    If $sWhy <> "" Then ConsoleWrite("[info] click on the right button: " & $sWhy & @CRLF)
    Return _TCheck($sWhy = "", "the click on the right button reached the app")
EndFunc

; Starts a copy, waits for its main window and sends it one close request,
; no click before. Two checks: the copy ended with the request, and it ended
; cleanly - a close that fails after the slides stands apart from one that
; never works. Whatever comes of it, the copy does not stay behind.
Func _SmokeFreshClose($sExe, $sRequest, $sWho)
    Local $iClosesBefore = _SmokeCloses($sExe)
    Local $sClean = $sWho & " - with exit code 0 and one run of its close routine"
    Local $hFresh = _SmokeStart($sExe)
    Local $iFreshPid = -1
    Local $iState = 0
    If $hFresh <> 0 Then
        $iFreshPid = _SmokeProcessId($hFresh)
        $iState = _SmokeWait($iFreshPid, 10)
    EndIf

    If $iState <> 1 Then
        ConsoleWrite("[info] the fresh copy reached state " & $iState & ", windows:" & _SmokeWindows($iFreshPid) & @CRLF)
        _TCheck(False, $sWho)
        _TCheck(False, $sClean)
    Else
        Sleep(500)     ; the same pause the flow below gives the app
        Local $sWhy = _SmokeAskClose(_SmokeWindow($SMOKE_MAIN, $iFreshPid), $sRequest)
        If $sWhy <> "" Then ConsoleWrite("[info] " & $sRequest & ": " & $sWhy & @CRLF)
        Local $iEnded = _SmokeWaitEnded($hFresh, $SMOKE_CLOSE_TIMEOUT)
        If $iEnded <> $SMOKE_ENDED Then
            ConsoleWrite("[info] the fresh copy did not end - wait result " & $iEnded & ", windows:" & _
                         _SmokeWindows($iFreshPid) & @CRLF)
            _SmokeWhyOpen(_SmokeWindow($SMOKE_MAIN, $iFreshPid), 0)
            _SmokeLog($sExe)
        EndIf
        _TCheck($iEnded = $SMOKE_ENDED, $sWho)
        _TCheck(_SmokeClosedCleanly($hFresh, $iClosesBefore, $sExe), $sClean)
    EndIf

    _SmokeEndApp($hFresh)
    _WinAPI_CloseHandle($hFresh)
EndFunc

; Prints what the windows of the app and their threads show while the app
; should have ended: whether they still take messages or hang in a move or
; a menu loop.
Func _SmokeWhyOpen($hMain, $hVisualizer)
    ConsoleWrite("[info] main window: " & _SmokeThreadState($hMain) & @CRLF)
    If $hVisualizer <> 0 Then
        ConsoleWrite("[info] visualizer window: " & _SmokeThreadState($hVisualizer) & @CRLF)
    EndIf
    Local $aPos = WinGetPos($hMain)
    If IsArray($aPos) Then
        ConsoleWrite("[info] main window at " & $aPos[0] & "," & $aPos[1] & " " & $aPos[2] & "x" & $aPos[3] & _
                     ", state " & WinGetState($hMain) & @CRLF)
    EndIf
EndFunc

; True when a window is at another place than before.
Func _SmokeMoved($aBefore, $aAfter)
    If Not IsArray($aBefore) Or Not IsArray($aAfter) Then Return False
    Return Not _TNear($aBefore[0], $aBefore[1], $aAfter[0], $aAfter[1], 1)
EndFunc

; Waits for the app to slide the window away from a position and returns
; where it comes to rest: x, y, width, height. Nothing moved: the position
; it started from.
Func _SmokeWaitSlide($aBefore, $hWnd)
    Local $aLast = $aBefore
    Local $iTimer = TimerInit()
    While IsArray($aLast) And TimerDiff($iTimer) < 3000
        Sleep(150)
        Local $aNow = WinGetPos($hWnd)
        If Not IsArray($aNow) Then ExitLoop
        If _SmokeMoved($aBefore, $aNow) Then
            ; It has moved; two samples apart that agree mean it rests
            If Not _SmokeMoved($aLast, $aNow) Then ExitLoop
            $aLast = $aNow
        EndIf
    WEnd
    Return $aLast
EndFunc

If $CmdLine[0] < 1 Then
    ConsoleWrite("[ERROR] usage: exe_smoke.au3 <compiled exe>" & @CRLF)
    Exit 1
EndIf

Local $sExe = StringReplace($CmdLine[1], "/", "\")
If StringInStr($sExe, "\") = 0 Then $sExe = @WorkingDir & "\" & $sExe
If Not FileExists($sExe) Then
    ConsoleWrite("[ERROR] the compiled app was not found" & @CRLF)
    Exit 1
EndIf

Local $sSettings = _SmokeSettings($sExe)
If $sSettings = "" Then
    ConsoleWrite("[ERROR] the exe has a settings file of its own - run the smoke against a build in a temporary folder" & @CRLF)
    Exit 1
EndIf

DirCreate($SMOKE_PROOF_DIR)
_InitDpiAwareness()     ; window sizes in real pixels, the way the app sees them
_GDIPlus_Startup()

ConsoleWrite("=== Smoke: the compiled app ===" & @CRLF)
Local $iOthers = 0
_SmokeCopies($sExe, $iOthers)
ConsoleWrite("[info] smoke pid " & @AutoItPID & ", other copies of the app on this machine: " & $iOthers & @CRLF)

; The requests another program can send to close the app, each against a
; copy that was only started
_SmokeFreshClose($sExe, $SMOKE_POST_CLOSE, "a freshly started copy ended with its main window")
_SmokeWaitFree($sExe)
_SmokeFreshClose($sExe, $SMOKE_SYSTEM_CLOSE, "a freshly started copy ended with the close command of its window")
_SmokeWaitFree($sExe)

Local $hApp = _SmokeStart($sExe)
_TCheck($hApp <> 0, "the app started")
If $hApp = 0 Then
    _SmokeRemoveSettings($sSettings)
    _TFinish()
EndIf
Local $iPid = _SmokeProcessId($hApp)
ConsoleWrite("[info] app pid " & $iPid & @CRLF)

Local $iState = _SmokeWait($iPid, 10)
If $iState = 2 Then
    ConsoleWrite("[SKIP] the app already runs - a second copy says: " & _
                 _SmokeDialogText($iPid, $SMOKE_RUNNING) & @CRLF)
Else
    Local $hVisualizer = _SmokeWindow($SMOKE_VISUALIZER, $iPid)
    Local $hMain = _SmokeWindow($SMOKE_MAIN, $iPid)
    _TCheck($iState = 1, "the main window of the app appeared")
    _TCheck($hVisualizer <> 0, "the visualizer window of the app appeared")
    If $iState = 3 Then ConsoleWrite("[info] the app reported: " & _SmokeDialogText($iPid, $SMOKE_FAILED) & @CRLF)
    If $iState = 0 Then ConsoleWrite("[info] windows of the app:" & _SmokeWindows($iPid) & @CRLF)

    If $hVisualizer <> 0 And $hMain <> 0 Then
        Sleep(500)     ; the frame the app draws first
        _SmokeCapture($hVisualizer, "exe-visualizer")
        _SmokeCapture($hMain, "exe-main")

        ; BM_CLICK reaches the button only while its window is active
        WinActivate($hMain)
        Sleep(300)
        Local $aBefore = WinGetPos($hMain)
        If _SmokeClickRight($hMain) Then
            Local $aParked = _SmokeWaitSlide($aBefore, $hMain)
            _TCheck(_SmokeMoved($aBefore, $aParked), "the click on the right button parked the window")
            _SmokeCapture($hVisualizer, "exe-after-right")

            If _SmokeClickRight($hMain) Then
                Local $aBackIn = _SmokeWaitSlide($aParked, $hMain)
                Local $bBack = False
                If IsArray($aBackIn) Then $bBack = _TNear($aBefore[0], $aBefore[1], $aBackIn[0], $aBackIn[1], 2)
                _TCheck($bBack, "the second click brought the window back to where it was")
            EndIf
        EndIf

        ; The close of the main window ends the app - cleanly, like the others
        Local $iClosesBefore = _SmokeCloses($sExe)
        Local $sClosed = _SmokeClose($hMain)
        If $sClosed <> "" Then ConsoleWrite("[info] close of the main window: " & $sClosed & @CRLF)
        Local $iEnded = _SmokeWaitEnded($hApp, $SMOKE_CLOSE_TIMEOUT)
        If $iEnded <> $SMOKE_ENDED Then
            ConsoleWrite("[info] the app did not end - wait result " & $iEnded & ", windows of the app:" & _
                         _SmokeWindows($iPid) & @CRLF)
            _SmokeWhyOpen($hMain, $hVisualizer)
            ; Only a probe, the check below stays with the close request:
            ; the way the close command of the window's menu would take
            Local $sWhy = _SmokeSend($hMain, $SMOKE_SYSCOMMAND, $SMOKE_SC_CLOSE, $SMOKE_PROBE_TIMEOUT)
            Local $iByCommand = _SmokeWaitEnded($hApp, $SMOKE_CLOSE_TIMEOUT)
            ConsoleWrite("[info] SC_CLOSE: " & $sWhy & ", ended: " & _SmokeYesNo($iByCommand = $SMOKE_ENDED) & @CRLF)
        EndIf
        _TCheck($iEnded = $SMOKE_ENDED, "the app ended with its main window")
        _TCheck(_SmokeClosedCleanly($hApp, $iClosesBefore, $sExe), "the app ended with exit code 0 and one run of its close routine")
    EndIf
EndIf

_SmokeLog($sExe)

; Whatever went wrong above, the copy the smoke started does not stay behind
_SmokeEndApp($hApp)
_TCheck(_SmokeWaitEnded($hApp, 0) = $SMOKE_ENDED, "the copy the smoke started is gone")
_WinAPI_CloseHandle($hApp)

Local $sCopies = _SmokeCopies($sExe, $iOthers)
_TCheck($sCopies = "", "no copy of the app from the build folder is left" & $sCopies)

_SmokeRemoveSettings($sSettings)
_GDIPlus_Shutdown()
_TFinish()
