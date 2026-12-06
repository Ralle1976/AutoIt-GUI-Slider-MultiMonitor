#include-once
#include "..\includes\GlobalVars.au3"
#include "..\includes\Constants.au3"
#include "DpiAwareness.au3"

; ==========================================
; Schriften der Fenster der App
;
; AutoIt rechnet eine Schrift in Punkt mit dem Bildschirm des Prozesses um -
; nicht mit dem Monitor, auf dem das Fenster steht. Auf dem Gate-Rechner
; gemessen: eine Schrift in Punkt bleibt auf allen drei Monitoren gleich
; gross (193x24 Pixel), auch auf dem Monitor mit der doppelten DPI.
;
; Die Fenster der App sollen aber mit dem Monitor waechsen, auf dem sie
; stehen - so wie es die Visualizer-Fenster schon tun. Deshalb entstehen
; ihre Schriften hier: mit der Hoehe in Pixeln, die der Monitor verlangt.
; ==========================================

; Die Schrift eines Fensters: ihre Hoehe in Pixeln, aus den Punkten und der
; DPI des Monitors, auf dem das Fenster steht. 72 Punkte sind ein Zoll.
; Die negative Hoehe ist die Hoehe der Zeichen in Pixeln.
Func _CreateWindowFont($iPoints, $iWeight, $iDpi)
    If $iDpi <= 0 Then $iDpi = $DPI_DEFAULT
    Local $iHeight = -Int($iPoints * $iDpi / 72 + 0.5)
    Local $hFont = DllCall("gdi32.dll", "handle", "CreateFontW", _
                           "int", $iHeight, "int", 0, "int", 0, "int", 0, _
                           "int", $iWeight, "int", 0, "int", 0, "int", 0, _
                           "int", 1, "int", 0, "int", 0, "int", 0, "int", 0, _
                           "wstr", "Segoe UI")
    If @error Then Return 0
    Return $hFont
EndFunc

; Setzt die Schrift, mit der ein Control zeichnet (WM_SETFONT).
Func _SetControlFont($hControl, $hFont)
    If $hControl = 0 Or $hFont = 0 Then Return False
    DllCall("user32.dll", "ptr", "SendMessageW", "hwnd", $hControl, "uint", 0x0030, _
            "wparam", $hFont, "lparam", 1)
    Return True
EndFunc

; Setzt die Schrift aller Controls eines Fensters: Labels, Tasten und
; Eingabefelder. Die Controls einer Klasse, in der Reihenfolge, in der
; Windows sie nennt - die erste Nummer ohne Control beendet die Klasse.
Func _SetWindowFonts($hWnd, $hFont)
    If $hWnd = 0 Or $hFont = 0 Then Return False
    Local $sClasses[3] = ["Static", "Button", "Edit"]
    For $c = 0 To UBound($sClasses) - 1
        For $i = 1 To 20
            Local $hControl = ControlGetHandle($hWnd, "", "[CLASS:" & $sClasses[$c] & ";INSTANCE:" & $i & "]")
            If $hControl = 0 Then ExitLoop
            _SetControlFont($hControl, $hFont)
        Next
    Next
    Return True
EndFunc

; Gibt eine Schrift wieder frei: sie gehoert dem Prozess, nicht dem Fenster.
Func _DeleteWindowFont($hFont)
    If $hFont = 0 Then Return False
    DllCall("gdi32.dll", "bool", "DeleteObject", "handle", $hFont)
    Return True
EndFunc
