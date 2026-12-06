#cs ----------------------------------------------------------------------------
 Probe: the status label of the main window

 The compiled app shows no green status line any more, and the picture of
 its window has no text at the bottom. The live proof measures the window it
 opens itself and finds eight texts - so the label is there there and empty
 in the app. The probe walks the app's way: the window, then _ShowGUI, and
 reads the status label after every step.

 It prints [PROBE:] lines and makes no claim.
#ce ----------------------------------------------------------------------------

#include "../src/includes/GlobalVars.au3"
#include "../src/includes/Constants.au3"
#include "../src/modules/MonitorDetection.au3"
#include "../src/modules/DpiAwareness.au3"
#include "../src/modules/MainWindow.au3"
#include "../src/modules/GUIControl.au3"
#include "control_text.au3"

ConsoleWrite("PROBE: === the status label of the main window ===" & @CRLF)

_InitDpiAwareness()
Local $aMonitors = _GetMonitors()

If Not _CreateMainGUI() Then
    ConsoleWrite("PROBE: the window did not open" & @CRLF)
    Exit 1
EndIf
GUISetState(@SW_SHOW, $g_hMainGUI)
Sleep(400)

; The way of the app: the factor of the monitor, then the window on it
_SetGuiScale(_GetMonitorScale(1))
ConsoleWrite("PROBE: the factor of the app: " & $g_fGuiScale & @CRLF)

Local $iStatus = $g_idLblStatus
ConsoleWrite("PROBE: the number of the status label: " & $iStatus & @CRLF)

; The label of the window, found by its class
Local $sID = "[CLASS:Static;INSTANCE:3]"
Local $aRect = ControlGetPos($g_hMainGUI, "", $sID)
ConsoleWrite("PROBE: the third label of the window: " & $aRect[0] & "," & $aRect[1] & _
             " " & $aRect[2] & "x" & $aRect[3] & @CRLF)
ConsoleWrite("PROBE: its text: '" & ControlGetText($g_hMainGUI, "", $sID) & "'" & @CRLF)

; The app's way: the status is set after the window is shown
_UpdateStatus("Bereit", 0x00FF00)
Sleep(300)
ConsoleWrite("PROBE: after _UpdateStatus: '" & ControlGetText($g_hMainGUI, "", $sID) & "'" & @CRLF)

; And the way of the app at the start
_ShowGUI()
Sleep(400)
_RefreshMainGuiFonts()
ConsoleWrite("PROBE: after _ShowGUI: '" & ControlGetText($g_hMainGUI, "", $sID) & "'" & @CRLF)
ConsoleWrite("PROBE: the status number now: " & $g_idLblStatus & @CRLF)

Local $aText = ControlGetText($g_hMainGUI, "", $sID)
Local $iWidth = 0
Local $iHeight = 0
Local $bMeasured = _ControlTextSize(ControlGetHandle($g_hMainGUI, "", $sID), $aText, $iWidth, $iHeight)
ConsoleWrite("PROBE: measured: " & $bMeasured & " " & $iWidth & "x" & $iHeight & @CRLF)

; The way of the app: the window on the monitor with 200 %
_CenterOnMonitor($g_hMainGUI, 1)
Sleep(600)
__RefreshMainGuiFonts()
Sleep(300)
Local $aAfter = ControlGetPos($g_hMainGUI, "", $sID)
ConsoleWrite("PROBE: after the move: " & $aAfter[0] & "," & $aAfter[1] & " " & _
             $aAfter[2] & "x" & $aAfter[3] & " text: '" & ControlGetText($g_hMainGUI, "", $sID) & "'" & @CRLF)
ConsoleWrite("PROBE: the window: " & WinGetPos($g_hMainGUI)[2] & "x" & WinGetPos($g_hMainGUI)[3] & @CRLF)

GUIDelete($g_hMainGUI)
$g_hMainGUI = 0
ConsoleWrite("PROBE: === done ===" & @CRLF)
