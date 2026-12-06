#include-once
#include "..\includes\GlobalVars.au3"
#include "VisualizationLayout.au3"

; ==========================================
; Visualisierung - der Wechsel eines Frames
; ==========================================
; Wann der Visualizer neu zu zeichnen hat. Die Hauptschleife fragt alle
; 100 ms nach einem Update (main.au3). Früher zeichnete _UpdateVisualization()
; (Visualization.au3) darauf immer einen ganzen Frame: achtmal in der Sekunde
; ein Bild, das sich nicht geändert hatte - in Ruhe 5 bis 7 % eines Kerns,
; gemessen an der kompilierten App auf einem Schreibtisch mit drei Monitoren.
; Jetzt vergleicht sie den Schlüssel des Frames mit dem des zuletzt
; gezeichneten.

; Der Schlüssel des zuletzt gezeichneten Frames. Das Schließen des
; Visualizers setzt ihn zurück (Visualization.au3): "" ist nie der Schlüssel
; eines Frames, also zeichnet der erste Aufruf nach einem Start immer.
Global $g_sVisualFrameDrawn = ""

; Alles, wovon ein Bild abhängt, als Text: die Monitore mit der Skalierung
; ihrer Legende, der aktuelle und der gehoverte Monitor, ob das Fenster
; ausgeparkt ist und wo, und die Größe des Bildes. Die Texte, die Farben und
; der Info-Button sind feste Werte. $g_fScale ergibt sich aus den Monitoren
; und der Bildgröße (_BuildVisualLayout).
; Wer im Zeichnen (VisualizationDraw.au3) einen Eingang hinzufügt, trägt ihn
; hier ein. Die Regel FRAME001 des Analyzers prüft das.
Func _VisualFrameKey()
    Local $sKey = $g_fVisFactor & "|" & $g_iVisWidth & "|" & $g_iVisHeight
    $sKey &= "|" & $g_aMonitors[0][0]

    For $i = 1 To $g_aMonitors[0][0]
        $sKey &= "|" & $g_aMonitors[$i][0] & "," & $g_aMonitors[$i][1] & _
                 "," & $g_aMonitors[$i][2] & "," & $g_aMonitors[$i][3] & "," & $g_aMonitorScaling[$i]
    Next

    $sKey &= "|" & $g_iCurrentScreenNumber & "|" & $g_iHoveredMonitor
    $sKey &= "|" & $g_bWindowIsOut & "|" & $g_sWindowIsAt & "|" & $g_iVisibleEdgePixels

    ; Das Rechteck des Slider-Fensters, aus dem der Marker gezeichnet wird.
    ; Gibt es kein Fenster, zeichnet der Frame auch keinen Marker.
    Local $aPos = 0
    If IsHWnd($g_hMainGUI) Then $aPos = WinGetPos($g_hMainGUI)
    If IsArray($aPos) Then
        $sKey &= "|" & $aPos[0] & "," & $aPos[1] & "," & $aPos[2] & "," & $aPos[3]
    Else
        $sKey &= "|no window"
    EndIf
    Return $sKey
EndFunc
