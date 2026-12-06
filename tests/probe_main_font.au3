#cs ----------------------------------------------------------------------------
 Probe: the font of the main window

 The live proof found no measurable text in the main window: "0 of 8 text(s)
 measured". The probe walks the same way: it opens the main window, reads
 the fonts it created, asks a control for its font and measures a text with
 it.

 It prints [PROBE:] lines and makes no claim.
#ce ----------------------------------------------------------------------------

#include "../SliderSystem.au3"
#include "../src/modules/MainWindow.au3"
#include "control_text.au3"

ConsoleWrite("PROBE: === the font of the main window ===" & @CRLF)

_InitDpiAwareness()
Local $aMonitors = _GetMonitors()

If Not _CreateMainGUI() Then
    ConsoleWrite("PROBE: the window did not open" & @CRLF)
    Exit 1
EndIf
GUISetState(@SW_SHOW, $g_hMainGUI)
Sleep(500)

For $i = 0 To UBound($g_aMainGuiFonts) - 1
    ConsoleWrite("PROBE: font " & $i & " (" & $g_aMainGuiFonts[$i][0] & " point): handle " & _
                 $g_aMainGuiFonts[$i][2] & @CRLF)
Next

Local $hLabel = ControlGetHandle($g_hMainGUI, "", "[CLASS:Static;INSTANCE:1]")
ConsoleWrite("PROBE: the window of the label: " & $hLabel & @CRLF)

Local $aFont = DllCall("user32.dll", "ptr", "SendMessageW", "hwnd", $hLabel, "uint", 0x0031, _
                       "wparam", 0, "lparam", 0)
ConsoleWrite("PROBE: WM_GETFONT: " & $aFont[0] & " error " & @error & @CRLF)

Local $hDC = _WinAPI_GetDC($hLabel)
ConsoleWrite("PROBE: the context of the label: " & $hDC & @CRLF)

If $hDC <> 0 And $aFont[0] <> 0 Then
    Local $hPrevious = _WinAPI_SelectObject($hDC, $aFont[0])
    Local $aCurrent = DllCall("gdi32.dll", "handle", "GetCurrentObject", "handle", $hDC, "uint", 6)
    ConsoleWrite("PROBE: selected: " & $aCurrent[0] & " same: " & ($aCurrent[0] = $aFont[0]) & @CRLF)
EndIf

Local $iWidth = 0
Local $iHeight = 0
Local $bMeasured = _ControlTextSize($hLabel, "Multi-Monitor Slider", $iWidth, $iHeight)
ConsoleWrite("PROBE: measured: " & $bMeasured & " " & $iWidth & "x" & $iHeight & @CRLF)

Local $iTallest = 0
Local $iMisfits = _ControlTextsFit($g_hMainGUI, "main window", 8, $iTallest)
ConsoleWrite("PROBE: the fit of the texts: " & $iMisfits & " tallest " & $iTallest & @CRLF)

GUIDelete($g_hMainGUI)
$g_hMainGUI = 0
_DeleteMainGuiFonts()
ConsoleWrite("PROBE: === done ===" & @CRLF)
