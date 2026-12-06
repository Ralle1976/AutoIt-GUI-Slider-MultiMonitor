#cs ----------------------------------------------------------------------------
 Probe: how a font with a height in pixels is made

 The app needs a font that grows with the monitor. AutoIt computes a font in
 points from the screen of the process - not from the monitor the window
 stands on. Two ways out: a font of its own (CreateFontW) or a font of
 AutoIt with a size in pixels. The probe tries both and measures the text
 they produce.

 It prints [PROBE:] lines and makes no claim.
#ce ----------------------------------------------------------------------------

#include <GUIConstantsEx.au3>
#include <WindowsConstants.au3>
#include "control_text.au3"

ConsoleWrite("PROBE: === a font with a height in pixels ===" & @CRLF)

Local $hGUI = GUICreate("probe", 400, 300, 0, 0, BitOR($WS_POPUP, $WS_BORDER), $WS_EX_TOOLWINDOW)
Local $lbl = GUICtrlCreateLabel("Multi-Monitor Slider", 10, 10, 380, 30)
GUISetState(@SW_SHOW, $hGUI)
Sleep(300)

; The call of the app, with its error codes
Local $hFont = DllCall("gdi32.dll", "handle", "CreateFontW", _
                       "int", -21, "int", 0, "int", 0, "int", 0, _
                       "int", 800, "int", 0, "int", 0, "int", 0, _
                       "int", 1, "int", 0, "int", 0, "int", 0, "int", 0, _
                       "wstr", "Segoe UI")
ConsoleWrite("PROBE: CreateFontW: handle " & $hFont & " error " & @error & " extended " & @extended & @CRLF)

; The same without the face name
Local $hPlain = DllCall("gdi32.dll", "handle", "CreateFontW", _
                        "int", -21, "int", 0, "int", 0, "int", 0, _
                        "int", 800, "int", 0, "int", 0, "int", 0, _
                        "int", 1, "int", 0, "int", 0, "int", 0, "int", 0, _
                        "wstr", "")
ConsoleWrite("PROBE: CreateFontW without a name: handle " & $hPlain & " error " & @error & " extended " & @extended & @CRLF)

; The ANSI version
Local $hAnsi = DllCall("gdi32.dll", "handle", "CreateFontA", _
                       "int", -21, "int", 0, "int", 0, "int", 0, _
                       "int", 800, "int", 0, "int", 0, "int", 0, _
                       "int", 1, "int", 0, "int", 0, "int", 0, "int", 0, _
                       "str", "Arial")
ConsoleWrite("PROBE: CreateFontA: handle " & $hAnsi & " error " & @error & " extended " & @extended & @CRLF)

; The font of AutoIt, with a size in points and one in pixels
Local $hPoints = GUIFontCreate(16, 800, 0, "Arial")
ConsoleWrite("PROBE: GUIFontCreate(16 point): handle " & $hPoints & @CRLF)
Local $hPixels = GUIFontCreate(-21, 800, 0, "Arial")
ConsoleWrite("PROBE: GUIFontCreate(-21 pixel): handle " & $hPixels & @CRLF)

; What the texts measure with them
Func _Measure($hControl, $hFont, $sTag)
    If $hFont = 0 Then
        ConsoleWrite("PROBE: " & $sTag & ": no font" & @CRLF)
        Return
    EndIf
    DllCall("user32.dll", "ptr", "SendMessageW", "hwnd", $hControl, "uint", 0x0030, "wparam", $hFont, "lparam", 1)
    Sleep(200)
    Local $iWidth = 0
    Local $iHeight = 0
    Local $bMeasured = _ControlTextSize($hControl, "Multi-Monitor Slider", $iWidth, $iHeight)
    ConsoleWrite("PROBE: " & $sTag & ": measured " & $bMeasured & " " & $iWidth & "x" & $iHeight & @CRLF)
EndFunc

_Measure($lbl, $hFont, "CreateFontW")
_Measure($lbl, $hAnsi, "CreateFontA")
_Measure($lbl, $hPoints, "16 point")
_Measure($lbl, $hPixels, "-21 pixel")

GUIDelete($hGUI)
ConsoleWrite("PROBE: === done ===" & @CRLF)
