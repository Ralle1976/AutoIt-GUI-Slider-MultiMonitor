#cs ----------------------------------------------------------------------------
 Clicks of the smoke test on the app's own button

 The slider window is parked and brought back by clicks on its right
 button. A click is BM_CLICK, sent to the button - and before it the main
 window is activated: Windows lets that message fail while the window is
 not active, and the foreground is not the smoke's to keep. What was active
 before each click is written.

 Used by exe_smoke.au3.
#ce ----------------------------------------------------------------------------

#include-once
#include <WinAPI.au3>
#include "assert.au3"
#include "smoke_tools.au3"

Global Const $SMOKE_ACTIVATE_TIMEOUT = 2000     ; how long the main window is tried to be activated

; Who has the foreground: "the app", "the smoke", "another program" or "no
; window". No name of a window comes into the log.
Func _SmokeForeground($iPid)
    Local $aFore = DllCall("user32.dll", "hwnd", "GetForegroundWindow")
    If @error Then Return "an unknown window"
    Local $hFore = $aFore[0]
    If $hFore = 0 Then Return "no window"
    Local $iForePid = WinGetProcess($hFore)
    If $iForePid = $iPid Then Return "the app"
    If $iForePid = @AutoItPID Then Return "the smoke"
    Return "another program"
EndFunc

; Activates the main window and lets the activation settle: activated or
; not, the click is tried - what the window does tells what came of it.
Func _SmokeActivate($hMain)
    Local $iTimer = TimerInit()
    While WinActive($hMain) = 0 And TimerDiff($iTimer) < $SMOKE_ACTIVATE_TIMEOUT
        WinActivate($hMain)
        Sleep(100)
    WEnd
    Sleep(300)
EndFunc

; Clicks the right button of the main window; True when the click reached
; it. The window is activated first: Windows lets BM_CLICK fail while the
; window is not active. $sClick names the click in the log.
Func _SmokeClickRight($hMain, $iPid, $sClick)
    Local $aFound = DllCall("user32.dll", "hwnd", "FindWindowExW", "hwnd", $hMain, "hwnd", 0, _
                            "wstr", "Button", "wstr", $SMOKE_RIGHT_BUTTON)
    Local $hButton = 0
    If Not @error Then $hButton = $aFound[0]
    If Not _TCheck($hButton <> 0, "the right button of the app was found") Then Return False

    Local $bActive = WinActive($hMain) <> 0
    Local $sForeground = _SmokeForeground($iPid)
    _SmokeActivate($hMain)
    ConsoleWrite("[info] " & $sClick & ": the main window is active " & _SmokeYesNo(WinActive($hMain) <> 0) & _
                 ", the button is enabled " & _SmokeYesNo(_WinAPI_IsWindowEnabled($hButton)) & _
                 "; before the activation the window was active " & _SmokeYesNo($bActive) & _
                 " and the foreground belonged to " & $sForeground & @CRLF)

    Local $sWhy = _SmokeClick($hButton)
    If $sWhy <> "" Then ConsoleWrite("[info] click on the right button: " & $sWhy & @CRLF)
    Return _TCheck($sWhy = "", "the click on the right button reached the app")
EndFunc
