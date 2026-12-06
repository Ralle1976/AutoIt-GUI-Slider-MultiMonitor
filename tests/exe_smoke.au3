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

 Nothing but the copy the smoke started is read, moved or ended - it keeps
 that copy's process handle from its start, and the copy is gone when the
 smoke ends: left running, it would block every later start of the app.

     exe_smoke.au3 <compiled exe>

 Exit code 1 and an [ERROR] line when a check fails.
#ce ----------------------------------------------------------------------------

#include <GDIPlus.au3>
#include <WinAPI.au3>
#include <SendMessage.au3>
#include "../src/modules/DpiAwareness.au3"
#include "assert.au3"

Global $g_sProofDir = @ScriptDir & "\output\proof"

Global Const $SMOKE_VISUALIZER = "Anzeigeeinstellungen - GUI Slider"
Global Const $SMOKE_MAIN = "Multi-Monitor Slider"
Global Const $SMOKE_RUNNING = "Information"     ; the dialog of a second instance
Global Const $SMOKE_FAILED = "Fehler"           ; the dialog of a failed start
Global Const $SMOKE_RIGHT_BUTTON = "►"
Global Const $SMOKE_CLICK = 0x00F5               ; BM_CLICK
Global Const $SMOKE_FULL_CONTENT = 2             ; PW_RENDERFULLCONTENT
Global Const $SMOKE_EXECUTE_MASK = 0x0140        ; SEE_MASK_NOCLOSEPROCESS | SEE_MASK_NOASYNC
Global Const $SMOKE_STILL_ACTIVE = 259
Global Const $SMOKE_EXECUTE_INFO = "dword cbSize; ulong fMask; hwnd hwnd; ptr lpVerb; ptr lpFile;" & _
                                    "ptr lpParameters; ptr lpDirectory; int nShow; ptr hInstApp;" & _
                                    "ptr lpIDList; ptr lpClass; ptr hkeyClass; dword dwHotKey;" & _
                                    "ptr hIconMonitor; ptr hProcess"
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

; Starts the app through its exe and returns the handle of its process, or
; nothing when Windows did not start it.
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

; True while the process behind the handle runs.
Func _SmokeIsRunning($hProcess)
    Local $aCode = DllCall("kernel32.dll", "int", "GetExitCodeProcess", "handle", $hProcess, "dword*", 0)
    If @error Then Return False
    Local $bGotCode = ($aCode[0] <> 0)
    Return $bGotCode And ($aCode[1] = $SMOKE_STILL_ACTIVE)
EndFunc

; Ends the process behind the handle when it still runs - the copy this script
; started, and nothing else. True when it is gone afterwards.
Func _SmokeEndApp($hProcess)
    If Not _SmokeIsRunning($hProcess) Then Return True

    Local $aEnded = DllCall("kernel32.dll", "int", "TerminateProcess", "handle", $hProcess, "uint", 0)
    If @error Then Return False
    If $aEnded[0] = 0 Then Return False
    _WinAPI_WaitForSingleObject($hProcess, 3000)
    Return Not _SmokeIsRunning($hProcess)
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

; Writes an image of a window as it is on screen: its own content only.
Func _SmokeCapture($hWnd, $sName)
    Local $sPath = $g_sProofDir & "\" & $sName & ".png"
    Local $bSaved = False
    FileDelete($sPath)

    Local $aPos = WinGetPos($hWnd)
    If IsArray($aPos) Then
        Local $hWindowDC = _WinAPI_GetDC($hWnd)
        If $hWindowDC <> 0 Then
            Local $hMemoryDC = _WinAPI_CreateCompatibleDC($hWindowDC)
            Local $hBitmap = _WinAPI_CreateCompatibleBitmap($hWindowDC, $aPos[2], $aPos[3])
            Local $hPrevious = _WinAPI_SelectObject($hMemoryDC, $hBitmap)

            ; No UDF wraps PrintWindow
            Local $aPrint = DllCall("user32.dll", "int", "PrintWindow", "hwnd", $hWnd, _
                                    "handle", $hMemoryDC, "uint", $SMOKE_FULL_CONTENT)
            Local $bPrinted = False
            If Not @error Then $bPrinted = ($aPrint[0] <> 0)

            If $bPrinted Then
                Local $hImage = _GDIPlus_BitmapCreateFromHBITMAP($hBitmap)
                If $hImage <> 0 Then
                    _GDIPlus_ImageSaveToFile($hImage, $sPath)
                    $bSaved = FileExists($sPath)

                    ; A frame that stayed black shows no window
                    Local $iColor = _GDIPlus_BitmapGetPixel($hImage, Int($aPos[2] / 2), Int($aPos[3] / 2))
                    If $bSaved Then $bSaved = ($iColor >= 0) And (BitAND($iColor, 0xFFFFFF) <> 0)
                    _GDIPlus_BitmapDispose($hImage)
                EndIf
            EndIf

            _WinAPI_SelectObject($hMemoryDC, $hPrevious)
            _WinAPI_DeleteObject($hBitmap)
            _WinAPI_DeleteDC($hMemoryDC)
            _WinAPI_ReleaseDC($hWnd, $hWindowDC)
        EndIf
    EndIf
    Return _TCheck($bSaved, "image written: " & $sName & ".png")
EndFunc

; Clicks the right button of the main window; True when the button was found.
Func _SmokeClickRight($hMain)
    Local $aFound = DllCall("user32.dll", "hwnd", "FindWindowExW", "hwnd", $hMain, "hwnd", 0, _
                            "wstr", "Button", "wstr", $SMOKE_RIGHT_BUTTON)
    Local $hButton = 0
    If Not @error Then $hButton = $aFound[0]
    If Not _TCheck($hButton <> 0, "the right button of the app was found") Then Return False

    _SendMessage($hButton, $SMOKE_CLICK, 0, 0)
    Return True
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

Local $sExe = $CmdLine[1]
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

DirCreate($g_sProofDir)
_InitDpiAwareness()     ; window sizes in real pixels, the way the app sees them
_GDIPlus_Startup()

ConsoleWrite("=== Smoke: the compiled app ===" & @CRLF)
Local $hApp = _SmokeStart($sExe)
_TCheck($hApp <> 0, "the app started")
If $hApp = 0 Then
    _SmokeRemoveSettings($sSettings)
    _TFinish()
EndIf
Local $iPid = _SmokeProcessId($hApp)

Local $iState = _SmokeWait($iPid, 10)
If $iState = 2 Then
    ConsoleWrite("[SKIP] the app already runs - a second copy says: " & _
                 _SmokeDialogText($iPid, $SMOKE_RUNNING) & @CRLF)
ElseIf $iState = 3 Then
    _TCheck(False, "the main window of the app appeared")
    ConsoleWrite("the app reported: " & _SmokeDialogText($iPid, $SMOKE_FAILED) & @CRLF)
Else
    Local $hVisualizer = _SmokeWindow($SMOKE_VISUALIZER, $iPid)
    _TCheck($iState = 1, "the main window of the app appeared")
    _TCheck($hVisualizer <> 0, "the visualizer window of the app appeared")
    Local $hMain = _SmokeWindow($SMOKE_MAIN, $iPid)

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

        WinClose($hMain)     ; the close of the main window ends the app
        _TCheck(_WinAPI_WaitForSingleObject($hApp, 5000) = 0, "the app ended with its main window")
    EndIf
EndIf

; Whatever went wrong above, the copy the smoke started does not stay behind
_SmokeEndApp($hApp)
_TCheck(Not _SmokeIsRunning($hApp), "no copy of the app is left")
_WinAPI_CloseHandle($hApp)

_SmokeRemoveSettings($sSettings)
_GDIPlus_Shutdown()
_TFinish()
