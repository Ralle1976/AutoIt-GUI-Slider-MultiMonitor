#include-once
#include "..\includes\GlobalVars.au3"
#include "..\includes\Constants.au3"
#include "DpiAwareness.au3"

; ==========================================
; Schriften der Fenster der App
;
; AutoIt rechnet eine Schrift in Punkt mit dem Bildschirm des Prozesses um -
; nicht mit dem Monitor, auf dem das Fenster steht. Auf dem Gate-Rechner
; gemessen (drei Monitore mit 100 %, 150 % und 200 %): eine Schrift in Punkt
; bleibt auf allen drei gleich gross (193x24 Pixel), auch auf dem Monitor mit
; der doppelten DPI.
;
; Die Fenster der App sollen aber mit dem Monitor waechsen, auf dem sie
; stehen - so wie es die Visualizer-Fenster schon tun. Die Schrift bekommt
; darum die Punkte des Monitors: die Punkte des Bildschirms mal dem
; Verhaeltnis der beiden DPI. Bei 200 % sind es doppelt so viele Punkte, und
; die Schrift ist damit doppelt so gross - wie eine Schrift in Punkt, die
; AutoIt an einem Monitor mit 200 % anlegen wuerde.
; ==========================================

; Die Schrift eines Controls: ihre Groesse in Punkt, so dass sie auf dem
; Monitor, auf dem das Fenster steht, so gross ist wie eine Schrift in Punkt
; bei der DPI dieses Monitors. $iDpi ist die DPI dieses Monitors.
Func _SetWindowFont($iControl, $iPoints, $iWeight, $sFamily, $iDpi)
    If $iControl = 0 Or $iPoints <= 0 Then Return False

    ; AutoIt rechnet die Punkte mit dem Bildschirm des Prozesses um - mit
    ; dessen Skalierung also. Die Punkte des Monitors sind die Punkte des
    ; Bildschirms mal dem Verhaeltnis der beiden DPI.
    Local $fBase = _GetGuiScale()
    If $fBase <= 0 Then $fBase = 1.0
    If $iDpi <= 0 Then $iDpi = Int($DPI_DEFAULT * $fBase)

    Local $fPoints = $iPoints * $iDpi / ($DPI_DEFAULT * $fBase)
    If $fPoints < 1 Then $fPoints = 1

    GUICtrlSetFont($iControl, $fPoints, $iWeight, 0, $sFamily)
    Return True
EndFunc
