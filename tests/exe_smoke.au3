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

 The visualizer has to show the monitor map after the smoke asked it to draw
 itself again, in its image and on the screen - and the image has to be a
 whole frame, with its info button. The image is taken after the request: it
 does not tell whether the window answered the request itself or the main
 loop of the app had drawn again by then - the live proof asks the handler
of the window in its own process (proof_repaint.au3). The image of the
main window has to show its five buttons, and the screen has to show the
face of its left button where the image shows it (smoke_main.au3). And a
slide has to end where it should: the window is at rest when it stopped
moving for half a second, not when two samples happened to agree.

Before anything moves the smoke measures what the app costs at rest: its
processor time over ten seconds, at most 2 per cent of one core. While the
visualizer still drew at every update, a gate measured it at 5 to 7. The
line shows how the time spread over five slices and whether the cursor of
the machine moved: a cursor that crosses the map makes the visualizer draw,
and that is the cost of an input, not of the rest. Over the limit with a
cursor that moved, the smoke measures again, three times at the most; the
last measurement counts, whatever moved.

A second argument hands another limit, in per cent of one core. The red run
of the gate gives 1: its build draws a frame at every update and cost 2.8
per cent of one core in one gate and 7.3 in another - at the limit of 2 the
first was 0.8 points from passing.

 Both clicks on the right button go the same way (smoke_click.au3).

 The texts of the windows of the app are not measured here: measured across
 processes in the gate, they proved nothing (control_text.au3). The live
 proof measures them (proof_windows.au3).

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

     exe_smoke.au3 <compiled exe> [<per cent of one core the app may cost at rest>]

 Exit code 1 and an [ERROR] line when a check fails.
#ce ----------------------------------------------------------------------------

#include "../src/modules/DpiAwareness.au3"
#include "assert.au3"
#include "smoke_tools.au3"
#include "smoke_capture.au3"
#include "smoke_click.au3"
#include "smoke_main.au3"

Global Const $SMOKE_VISUALIZER = "Anzeigeeinstellungen - GUI Slider"
Global Const $SMOKE_MAIN = "Multi-Monitor Slider"
Global Const $SMOKE_RUNNING = "Information"     ; the dialog of a second instance
Global Const $SMOKE_FAILED = "Fehler"           ; the dialog of a failed start
Global Const $SMOKE_CLOSE_TIMEOUT = 5000
Global Const $SMOKE_SLIDE_TIMEOUT = 6000
Global Const $SMOKE_REST_TIME = 500             ; a window is at rest after this time without moving
Global Const $SMOKE_IDLE_MS = 10000             ; the time the app is left alone for the check of its cost at rest
Global Const $SMOKE_IDLE_SLICES = 5             ; the time goes in as many parts, so the line shows how it spread
Global Const $SMOKE_IDLE_MAX = 2                ; per cent of one core the app may cost at rest
Global Const $SMOKE_IDLE_TRIES = 3              ; measurements while the cursor keeps moving over the limit
Global Const $SMOKE_IDLE_DRIFT = 3              ; pixel a cursor may wander in a measurement that still counts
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

; True when the cursor of the machine left its place between two samples:
; by more than the few pixel a resting pointer may report on its own.
Func _SmokeCursorMoved($aStart, $aEnd)
    Return Abs($aEnd[0] - $aStart[0]) > $SMOKE_IDLE_DRIFT Or Abs($aEnd[1] - $aStart[1]) > $SMOKE_IDLE_DRIFT
EndFunc

; The app costs at most $iMaxShare per cent of one core while nothing moves.
; An app that only waits for its keys and its mouse stays clearly below.
; The line shows how the time spread over the slices and how far the cursor
; of the machine moved: a cursor that crosses the map makes the visualizer
; draw, and that is the cost of an input, not of the rest. A measurement
; over the limit with a moved cursor does not count and is taken again,
; $SMOKE_IDLE_TRIES at the most - the last one counts, whatever moved.
Func _SmokeIdleCheck($iPid, $iMaxShare)
    Local $sName = "the app at rest costs at most " & $iMaxShare & " % of one core"
    Local $iUsed = -1, $iWall = 0, $iShare = 0, $bCounted = False, $sAgain = ""
    Local $aSlices[0], $aStart[2], $aEnd[2], $sSlices = "", $i = 0, $iTry = 0

    For $iTry = 1 To $SMOKE_IDLE_TRIES
        $aStart = MouseGetPos()
        $iUsed = _SmokeIdleMs($iPid, $SMOKE_IDLE_MS / $SMOKE_IDLE_SLICES, $SMOKE_IDLE_SLICES, $iWall, $aSlices)
        $aEnd = MouseGetPos()
        If $iUsed < 0 Then ExitLoop

        $iShare = 100 * $iUsed / $iWall
        ; Under the limit a moved cursor costs nothing; over it, only a
        ; measurement without input says what the rest costs
        $bCounted = Not _SmokeCursorMoved($aStart, $aEnd) Or $iShare <= $iMaxShare Or $iTry = $SMOKE_IDLE_TRIES
        $sAgain = ""
        If Not $bCounted Then $sAgain = " - measured again"
        $sSlices = ""
        For $i = 0 To UBound($aSlices) - 1
            $sSlices &= $aSlices[$i] & " "
        Next
        ConsoleWrite("[info] idle: the app used " & $iUsed & " ms of processor time in " & Round($iWall) & _
                     " ms at rest, " & Round($iShare, 1) & " % of one core; in " & $SMOKE_IDLE_SLICES & _
                     " slices: " & StringTrimRight($sSlices, 1) & "; the cursor moved by " & _
                     Abs($aEnd[0] - $aStart[0]) & ", " & Abs($aEnd[1] - $aStart[1]) & " pixel" & $sAgain & @CRLF)
        If $bCounted Then ExitLoop
    Next

    If $iUsed < 0 Then
        _TCheck(False, $sName & " (Windows did not tell the processor time)")
    Else
        _TCheck($iShare <= $iMaxShare, $sName)
    EndIf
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

; Waits for the app to move a window away from a position and to let it
; rest, and returns where it comes to rest: x, y, width, height. The window
; is at rest when its position stayed the same for half a second: two
; samples said nothing - the last steps of a slide move it by a pixel, and
; the window was taken for resting a step before its end. $iMoving gets the
; time it was moving, in milliseconds. Nothing moved: the position it
; started from.
Func _SmokeWaitSlide($aBefore, $hWnd, ByRef $iMoving)
    Local $aRest = $aBefore
    Local $aLast = $aBefore
    $iMoving = 0
    Local $iTimer = TimerInit()
    Local $iStill = $iTimer
    Local $iFirst = 0, $iLast = 0
    Local $bMoved = False
    Local $aNow = 0
    While TimerDiff($iTimer) < $SMOKE_SLIDE_TIMEOUT
        Sleep(100)
        $aNow = WinGetPos($hWnd)
        If Not IsArray($aNow) Then ExitLoop
        If _SmokeMoved($aLast, $aNow) Then
            If Not $bMoved Then $iFirst = TimerDiff($iTimer)
            $bMoved = True
            $iLast = TimerDiff($iTimer)
            $iStill = TimerInit()
        EndIf
        $aLast = $aNow
        If $bMoved And TimerDiff($iStill) >= $SMOKE_REST_TIME Then
            $aRest = $aNow
            ExitLoop
        EndIf
    WEnd

    If $bMoved Then
        $aRest = $aLast
        $iMoving = $iLast - $iFirst
    EndIf
    Return $aRest
EndFunc

; The position of a window in one line, for the log.
Func _SmokeAt($aPos)
    If Not IsArray($aPos) Then Return "no position"
    Return $aPos[0] & "," & $aPos[1] & " " & $aPos[2] & "x" & $aPos[3]
EndFunc

If $CmdLine[0] < 1 Then
    ConsoleWrite("[ERROR] usage: exe_smoke.au3 <compiled exe> [<per cent of one core the app may cost at rest>]" & @CRLF)
    Exit 1
EndIf

Local $sExe = StringReplace($CmdLine[1], "/", "\")
If StringInStr($sExe, "\") = 0 Then $sExe = @WorkingDir & "\" & $sExe
If Not FileExists($sExe) Then
    ConsoleWrite("[ERROR] the compiled app was not found" & @CRLF)
    Exit 1
EndIf

; The limit of the cost at rest: the constant, unless a second argument
; hands another one
Local $iIdleMax = $SMOKE_IDLE_MAX
If $CmdLine[0] >= 2 Then $iIdleMax = Number($CmdLine[2])

Local $sSettings = _SmokeSettings($sExe)
If $sSettings = "" Then
    ConsoleWrite("[ERROR] the exe has a settings file of its own - run the smoke against a build in a temporary folder" & @CRLF)
    Exit 1
EndIf

DirCreate($SMOKE_PROOF_DIR)
_InitDpiAwareness()     ; window sizes in real pixels, the way the app sees them
_GDIPlus_Startup()

ConsoleWrite("=== Smoke: the compiled app ===" & @CRLF)
ConsoleWrite("[info] gui scale of this machine: " & _GetGuiScale() & @CRLF)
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
        ConsoleWrite("[info] main window " & _SmokeAt(WinGetPos($hMain)) & " pixel, visualizer " & _
                     _SmokeAt(WinGetPos($hVisualizer)) & @CRLF)
        Sleep(500)     ; the frame the app draws first
        _SmokeIdleCheck($iPid, $iIdleMax)

        ; The visualizer gets its map by being drawn into. It must not be
        ; left without it when Windows asks it to draw itself again - as it
        ; does when another window stopped covering it.
        _TCheck(_SmokeRepaint($hVisualizer), "the visualizer window took the request to draw itself again")
        _SmokeCapture($hVisualizer, "exe-visualizer")
        _SmokeCheckMap("exe-visualizer")
        _SmokeCheckFrame("exe-visualizer")
        _SmokeOnScreen($hVisualizer, "exe-visualizer")

        _SmokeCapture($hMain, "exe-main", 0)
        _SmokeCheckButtons($hMain, "exe-main")
        _SmokeMainOnScreen($hMain, "exe-main")
        Local $iGreen = 0
        Local $aGreen = _SmokeStatusInImage($hMain, "exe-main", $iGreen)
        _SmokeCheckStatus($hMain, "exe-main", $iGreen, $aGreen)
        _SmokeStatusOnScreen($hMain, "exe-main", $aGreen)
        If $iGreen < $SMOKE_STATUS_GREEN Then _SmokeStatusWhy($hMain, "exe-main")

        Local $aBefore = WinGetPos($hMain)
        Local $iMoving = 0
        If _SmokeClickRight($hMain, $iPid, "the first click") Then
            Local $aParked = _SmokeWaitSlide($aBefore, $hMain, $iMoving)
            ConsoleWrite("[info] park: the window moved for " & $iMoving & " ms, it rests at " & _SmokeAt($aParked) & @CRLF)
            _TCheck(_SmokeMoved($aBefore, $aParked), "the click on the right button parked the window")
            _TCheck(_SmokeRepaint($hVisualizer), "the visualizer window took the second request to draw itself again")
            _SmokeCapture($hVisualizer, "exe-after-right")
            _SmokeCheckMap("exe-after-right")
            _SmokeCheckFrame("exe-after-right")
            _SmokeOnScreen($hVisualizer, "exe-after-right")

            If _SmokeClickRight($hMain, $iPid, "the second click") Then
                Local $aBackIn = _SmokeWaitSlide($aParked, $hMain, $iMoving)
                ConsoleWrite("[info] back in: the window moved for " & $iMoving & " ms, it rests at " & _SmokeAt($aBackIn) & @CRLF)
                Local $bBack = False
                If IsArray($aBackIn) Then $bBack = _TNear($aBefore[0], $aBefore[1], $aBackIn[0], $aBackIn[1], 3)
                If Not $bBack Then
                    ConsoleWrite("[info] back in: it rests at " & _SmokeAt($aBackIn) & ", it was at " & _
                                 _SmokeAt($aBefore) & " before the first click" & @CRLF)
                EndIf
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
