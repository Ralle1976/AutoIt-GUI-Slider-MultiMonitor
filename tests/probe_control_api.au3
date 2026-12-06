#cs ----------------------------------------------------------------------------
 Probe: which API moves a control of an AutoIt GUI

 The main window has to be laid out again when it moves to a monitor with
 another display scaling. Which call does that, and how does the window of a
 control come? The probe tries the candidates and prints what worked.

 The candidates are called through Execute(), so a name AutoIt does not know
 ends the script at that point - with everything printed before it.

 It prints [PROBE:] lines and makes no claim.
#ce ----------------------------------------------------------------------------

#include <WindowsConstants.au3>
#include <GUIConstantsEx.au3>

Func _ProbeText($hWnd, $sId)
    Local $aPos = ControlGetPos($hWnd, "", $sId)
    If Not IsArray($aPos) Then Return "no position"
    Return $aPos[0] & "," & $aPos[1] & " " & $aPos[2] & "x" & $aPos[3]
EndFunc

ConsoleWrite("PROBE: === which API moves a control ===" & @CRLF)

Local $hGUI = GUICreate("probe", 400, 300, 0, 0, BitOR($WS_POPUP, $WS_BORDER), $WS_EX_TOOLWINDOW)
Local $lbl = GUICtrlCreateLabel("Multi-Monitor Slider", 10, 10, 380, 30)
Local $btn = GUICtrlCreateButton("Center", 10, 80, 100, 30)
GUISetState(@SW_SHOW, $hGUI)
Sleep(300)

ConsoleWrite("PROBE: label id " & $lbl & " button id " & $btn & @CRLF)
ConsoleWrite("PROBE: start " & _ProbeText($hGUI, "[CLASS:Static;INSTANCE:1]") & @CRLF)

; The window of a control, asked with its number
Local $hByNumber = ControlGetHandle($hGUI, "", $lbl)
ConsoleWrite("PROBE: handle by number: " & $hByNumber & @CRLF)
Local $hByClass = ControlGetHandle($hGUI, "", "[CLASS:Static;INSTANCE:1]")
ConsoleWrite("PROBE: handle by class: " & $hByClass & @CRLF)

; The child of the window with that number, asked from Windows itself
Local $hByDlgItem = DllCall("user32.dll", "ptr", "GetDlgItem", "hwnd", $hGUI, "int", $lbl)
ConsoleWrite("PROBE: handle by GetDlgItem: " & $hByDlgItem & @CRLF)

; SetWindowPos on that window
If $hByNumber <> 0 Then
    Local $bSet = DllCall("user32.dll", "bool", "SetWindowPos", "hwnd", $hByNumber, "hwnd", 0, _
                          "int", 50, "int", 60, "int", 200, "int", 40, "uint", 0x0004)
    Sleep(200)
    ConsoleWrite("PROBE: SetWindowPos: " & $bSet & " -> " & _ProbeText($hGUI, "[CLASS:Static;INSTANCE:1]") & @CRLF)
EndIf

; The last candidate: if AutoIt does not know it, the script ends here - with
; everything printed before it
Execute('GUICtrlSetPos(' & $lbl & ', 5, 6)')
Sleep(200)
ConsoleWrite("PROBE: GUICtrlSetPos -> " & _ProbeText($hGUI, "[CLASS:Static;INSTANCE:1]") & @CRLF)

GUIDelete($hGUI)
ConsoleWrite("PROBE: === done ===" & @CRLF)
