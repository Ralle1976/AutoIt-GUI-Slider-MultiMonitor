#cs ----------------------------------------------------------------------------
 Probe: what a window does when it moves to a monitor with another scaling

 The windows of the app carry their sizes in units of 100 % display scaling
 and grow with _ScaleGui(), which reads the scaling of the screen once for
 the whole process. The visualizer instead follows the DPI of its monitor.
 On a desk with two scalings the two disagree, and the README names that as
 a known gap.

 This probe measures what Windows and AutoIt really do: it puts a window with
 a 16 point font on every monitor of the desk and reports the size of the
 window, its own DPI, the size of its label and the height of the text in
 it. The numbers decide how the app has to scale - nothing here is assumed.

 It prints [info] lines and makes no claim.
#ce ----------------------------------------------------------------------------

#include <WindowsConstants.au3>
#include "../src/includes/GlobalVars.au3"
#include "../src/includes/Constants.au3"
#include "../src/modules/MonitorDetection.au3"
#include "../src/modules/DpiAwareness.au3"
#include "control_text.au3"

; The DPI Windows gives the window itself. 0 when the API is missing.
Func _WindowDpi($hWnd)
    Local $aDpi = DllCall("user32.dll", "uint", "GetDpiForWindow", "hwnd", $hWnd)
    If @error Then Return 0
    Return $aDpi[0]
EndFunc

ConsoleWrite("PROBE: === Probe: a window on monitors with different scaling ===" & @CRLF)

Local $iMode = _InitDpiAwareness()
Local $aMonitors = _GetMonitors()
ConsoleWrite("PROBE: awareness=" & _GetDpiAwarenessName($iMode) & " monitors=" & $aMonitors[0][0] & _
             " screen scale=" & _GetGuiScale() & @CRLF)

; The window of the probe: 400 x 300 pixel, a label in a 16 point font
Local $hGUI = GUICreate("probe", 400, 300, 0, 0, BitOR($WS_POPUP, $WS_BORDER), $WS_EX_TOOLWINDOW)
Local $lbl = GUICtrlCreateLabel("Multi-Monitor Slider", 10, 10, 380, 30)
GUICtrlSetFont($lbl, 16, 800, 0, "Arial")
GUISetState(@SW_SHOW, $hGUI)
Sleep(400)

For $i = 1 To $aMonitors[0][0]
    Local $iLeft = $g_aMonitors[$i][2]
    Local $iTop = $g_aMonitors[$i][3]
    Local $iWidth = $g_aMonitors[$i][0]
    Local $iHeight = $g_aMonitors[$i][1]

    ; The middle of the monitor
    WinMove($hGUI, "", $iLeft + Int($iWidth / 2) - 200, $iTop + Int($iHeight / 2) - 150)
    Sleep(800)

    Local $aPos = WinGetPos($hGUI)
    ; Das Label ueber seine Klasse suchen - so wie control_text.au3 es
    ; macht, denn diese Form hat sich auf dem Gate-Rechner bewiesen.
    Local $sID = "[CLASS:Static;INSTANCE:1]"
    Local $hLabel = ControlGetHandle($hGUI, "", $sID)
    Local $aRect = ControlGetPos($hGUI, "", $sID)
    Local $iTextWidth = 0
    Local $iTextHeight = 0
    Local $bMeasured = _ControlTextSize($hLabel, "Multi-Monitor Slider", $iTextWidth, $iTextHeight)

    ConsoleWrite("PROBE: monitor " & $i & ": " & $iWidth & "x" & $iHeight & _
                 " at " & $iLeft & "," & $iTop & _
                 " monitordpi=" & _GetMonitorDpi($i) & _
                 " windowdpi=" & _WindowDpi($hGUI) & _
                 " window=" & $aPos[2] & "x" & $aPos[3] & _
                 " label=" & $aRect[2] & "x" & $aRect[3] & _
                 " text=" & $iTextWidth & "x" & $iTextHeight & _
                 " measured=" & $bMeasured & @CRLF)

    ; Die Schrift neu auf diesem Monitor: waechst sie mit der DPI des
    ; Monitors, in dem das Fenster steht? GUICtrlSetFont will die Nummer des
    ; Controls, die Messung will sein Fenster.
    GUICtrlSetFont($lbl, 16, 800, 0, "Arial")
    Sleep(200)
    Local $iPointsWidth = 0
    Local $iPointsHeight = 0
    _ControlTextSize($hLabel, "Multi-Monitor Slider", $iPointsWidth, $iPointsHeight)

    ; Eine negative Groesse ist eine Hoehe in Pixeln
    GUICtrlSetFont($lbl, -64, 800, 0, "Arial")
    Sleep(200)
    Local $iPixelsWidth = 0
    Local $iPixelsHeight = 0
    _ControlTextSize($hLabel, "Multi-Monitor Slider", $iPixelsWidth, $iPixelsHeight)

    ConsoleWrite("PROBE: monitor " & $i & ": font in points " & $iPointsWidth & "x" & $iPointsHeight & _
                 " font in pixels(-64) " & $iPixelsWidth & "x" & $iPixelsHeight & @CRLF)
Next

; The same window, created on the monitor with the smallest scaling: does it
; come out in the size of that monitor?
Local $iSmallest = 0
Local $fSmallest = 0
For $i = 1 To $aMonitors[0][0]
    Local $iDpi = _GetMonitorDpi($i)
    If $iDpi > 0 Then
        If $iSmallest = 0 Or $iDpi < $fSmallest Then
            $iSmallest = $i
            $fSmallest = $iDpi
        EndIf
    EndIf
Next
ConsoleWrite("PROBE: monitor with the smallest scaling: " & $iSmallest & " at " & $fSmallest & " dpi" & @CRLF)

GUIDelete($hGUI)
ConsoleWrite("PROBE: === Probe done ===" & @CRLF)
