#include-once
#include "..\includes\GlobalVars.au3"
#include "..\includes\Constants.au3"
#include "MonitorDetection.au3"
#include "DpiAwareness.au3"
#include "Logging.au3"

; ==========================================
; Visualizer Layout & DPI-Skalierung
; ==========================================
; Enthält die Geometrie des Visualizers: die Flächen der Zeichenfläche, die
; Skalierungsberechnung, den Aufbau des gezeichneten Monitor-Layouts, den
; Treffer-Test für Klicks und den Marker des Slider-Fensters. Zeichnen und
; Klicks bauen auf denselben Funktionen auf.

Global $g_hVisualizerGUI = 0
Global $g_hGraphics = 0
Global $g_hBitmap = 0
Global $g_hBackBuffer = 0
; Das letzte fertige Bild: Es entsteht am Ende jedes Frames als Kopie des
; Backbuffers. Ein Neuzeichnen zeigt dieses und nie den Backbuffer - der
; steht erst zur Hälfte, solange ein Frame gezeichnet wird
Global $g_hPresentBitmap = 0
Global $g_hPresentGraphics = 0
; Die zwei Transformationen des Backbuffers: Die streckende zeichnet die
; Formen in Einheiten des Layouts, die Identität zeichnet Texte in Pixeln
Global $g_hVisScaleMatrix = 0
Global $g_hVisIdentityMatrix = 0
Global $g_iVisWidth = 600
Global $g_iVisHeight = 400
Global $g_fScale = 0.1  ; Skalierungsfaktor für die Darstellung

; Faktor zwischen den Pixeln des Fensters und den Einheiten des Layouts:
; 1 bei 100 % Anzeigeskalierung, 2 bei 200 %. 0 heißt: beim nächsten Start
; neu bestimmen. Ohne ihn wuchs das Fenster nicht mit, der Text in Punkt
; aber schon - bei 200 % war jedes Wort doppelt so groß wie sein Platz.
; Hier deklariert, weil das Zeichnen VisualizationDraw.au3 ihn liest, ohne
; die Steuerung Visualization.au3 einzubinden.
Global $g_fVisFactor = 0

; Monitor-Skalierungsfaktoren (Index = Monitor, 1-basiert)
Global $g_aMonitorScaling[$MAX_MONITORS + 1]

; Hover-Status
Global $g_iHoveredMonitor = 0
Global $g_iLastHoveredMonitor = 0

; Flächen der Zeichenfläche von oben nach unten: Titel, Karte, Hinweis,
; Legende. Steht auch im Modell tests/tools/visual_layout_model.py.
Global Const $VIS_MARGIN = 40             ; Rand links und rechts
Global Const $VIS_MAP_TOP = 72            ; erste Zeile der Karte
Global Const $VIS_FOOTER_PAD = 8          ; Rand unter der Legende
Global Const $VIS_LEGEND_COLUMNS = 3      ; Monitore pro Legendenzeile
Global Const $VIS_LEGEND_ROW_HEIGHT = 16
Global Const $VIS_HINT_HEIGHT = 16        ; Hinweiszeile über der Legende
Global Const $VIS_MIN_SCALE = 0.01
Global Const $VIS_MAX_SCALE = 2.0
Global Const $VIS_INFO_TOP = 14
Global Const $VIS_INFO_WIDTH = 100
Global Const $VIS_INFO_HEIGHT = 30

; Berechnet den Skalierungsfaktor des Layouts und die Beschriftung der Monitore
Func _CalculateScale()
    If Not IsArray($g_aMonitors) Then
        _LogError("_CalculateScale: Keine Monitor-Daten verfügbar")
        Return
    EndIf
    If $g_aMonitors[0][0] = 0 Then
        _LogError("_CalculateScale: Keine Monitor-Daten verfügbar")
        Return
    EndIf

    ; Skalierung für die Beschriftung jedes Monitors
    _CalculateMonitorScaling()

    ; Der Faktor ergibt sich aus dem Layout - hier wird er nur für das Log bestimmt
    Local $aRects = 0
    If Not _BuildVisualLayout($aRects) Then Return

    _LogDebug("Windows 11 Visualisierungs-Skalierung: " & $g_fScale)
EndFunc

; Berechnet DPI-Skalierung für jeden Monitor
Func _CalculateMonitorScaling()
    For $i = 1 To $g_iMonitorCount
        If $i > $MAX_MONITORS Then ExitLoop

        $g_aMonitorScaling[$i] = 1.0 ; Default 100%

        ; Erkenne DPI-Skalierung durch Systeminfo
        Local $fDetectedScale = _DetectMonitorDPIScale($i)
        If $fDetectedScale > 0 Then
            $g_aMonitorScaling[$i] = $fDetectedScale
            _LogDebug("Monitor " & $i & " DPI-Skalierung erkannt: " & Int($g_aMonitorScaling[$i] * 100) & "%")
            ContinueLoop
        EndIf

        ; Fallback: Erkenne typische DPI-Skalierungen durch physische Auflösung
        ; Das Details-Array ist 1-basiert (Index 0 bleibt ungenutzt) und wird
        ; nur im Extended-Pfad gefüllt - deshalb Device-Name prüfen.
        ; Ungefüllt hat es nur die Zeile 0: mit ">=" wurde für Monitor 1 eine
        ; Zeile gelesen, die es nicht gibt - der Prozess brach ab.
        If UBound($g_aMonitorDetails) > $i And UBound($g_aMonitorDetails, 2) >= 6 Then
            If $g_aMonitorDetails[$i][0] <> "" Then
                Local $sDeviceName = $g_aMonitorDetails[$i][0]
                Local $aPhysical = _GetPhysicalResolution($sDeviceName)

                If $aPhysical[0] > 0 And $aPhysical[1] > 0 Then
                    ; Berechne Skalierung aus Verhältnis physisch zu effektiv
                    ; Division durch 0 vermeiden (fehlerhafte Monitor-Geometrie)
                    Local $fScaleX = ($g_aMonitors[$i][0] > 0) ? ($aPhysical[0] / $g_aMonitors[$i][0]) : 1.0
                    Local $fScaleY = ($g_aMonitors[$i][1] > 0) ? ($aPhysical[1] / $g_aMonitors[$i][1]) : 1.0

                    ; Runde auf typische Windows-Skalierungen
                    Local $fAvgScale = ($fScaleX + $fScaleY) / 2
                    If $fAvgScale >= 0.95 And $fAvgScale <= 1.05 Then
                        $g_aMonitorScaling[$i] = 1.0   ; 100%
                    ElseIf $fAvgScale >= 1.20 And $fAvgScale <= 1.30 Then
                        $g_aMonitorScaling[$i] = 1.25  ; 125%
                    ElseIf $fAvgScale >= 1.45 And $fAvgScale <= 1.55 Then
                        $g_aMonitorScaling[$i] = 1.5   ; 150%
                    ElseIf $fAvgScale >= 1.70 And $fAvgScale <= 1.80 Then
                        $g_aMonitorScaling[$i] = 1.75  ; 175%
                    ElseIf $fAvgScale >= 1.95 And $fAvgScale <= 2.05 Then
                        $g_aMonitorScaling[$i] = 2.0   ; 200%
                    Else
                        ; Exakte Skalierung für ungewöhnliche Werte
                        $g_aMonitorScaling[$i] = $fAvgScale
                    EndIf

                    _LogDebug("Monitor " & $i & " DPI-Skalierung (physisch): " & Int($g_aMonitorScaling[$i] * 100) & "% (Berechnet: " & Round($fAvgScale, 2) & ")")
                EndIf
            EndIf
        EndIf

        ; Heuristik für typische Monitor-Auflösungen
        If $g_aMonitorScaling[$i] = 1.0 Then
            $g_aMonitorScaling[$i] = _HeuristicScaleDetection($i)
            If $g_aMonitorScaling[$i] > 1.0 Then
                _LogDebug("Monitor " & $i & " DPI-Skalierung (Heuristik): " & Int($g_aMonitorScaling[$i] * 100) & "%")
            EndIf
        EndIf
    Next
EndFunc

; Erkennt DPI-Skalierung über Windows-APIs
Func _DetectMonitorDPIScale($iMonitor)
    ; Die DPI-Abfrage liegt in DpiAwareness.au3 - dort ist auch der
    ; DPI-Awareness des Prozesses bekannt.
    Local $iDPI = _GetMonitorDpi($iMonitor)
    If $iDPI <= 0 Then Return 0

    Local $fScale = $iDPI / $DPI_DEFAULT ; 96 DPI = 100%

    ; Runde auf Windows-typische Werte
    If $fScale >= 0.95 And $fScale <= 1.05 Then Return 1.0
    If $fScale >= 1.20 And $fScale <= 1.30 Then Return 1.25
    If $fScale >= 1.45 And $fScale <= 1.55 Then Return 1.5
    If $fScale >= 1.70 And $fScale <= 1.80 Then Return 1.75
    If $fScale >= 1.95 And $fScale <= 2.05 Then Return 2.0

    Return $fScale
EndFunc

; Heuristische Skalierungserkennung basierend auf Monitor-Auflösung
Func _HeuristicScaleDetection($iMonitor)
    Local $iWidth = $g_aMonitors[$iMonitor][0]
    Local $iHeight = $g_aMonitors[$iMonitor][1]

    ; Typische 4K-Auflösungen bei Skalierung
    If ($iWidth = 2560 And $iHeight = 1440) Then
        ; Könnte 4K bei 150% Skalierung sein (3840x2160 -> 2560x1440)
        Return 1.5
    ElseIf ($iWidth = 1920 And $iHeight = 1080) Then
        ; Könnte 4K bei 200% Skalierung sein (3840x2160 -> 1920x1080)
        ; Oder native Full HD bei 100%
        ; Schwer zu unterscheiden - Default belassen
        Return 1.0
    ElseIf ($iWidth = 3072 And $iHeight = 1728) Then
        ; 4K bei 125% Skalierung (3840x2160 -> 3072x1728)
        Return 1.25
    ElseIf ($iWidth = 2160 And $iHeight = 1215) Then
        ; 4K bei 175% Skalierung (3840x2160 -> ~2194x1234)
        Return 1.75
    EndIf

    ; Standard-Wert
    Return 1.0
EndFunc

; Baut das im Visualizer gezeichnete Layout auf: die Monitore so, wie Windows
; sie anordnet - ein Faktor für alle, eine Lücke bleibt eine Lücke. Die
; DPI-Skalierung ist Beschriftung und geht nicht in die Geometrie ein.
; $aRects[$i][0..3] = X, Y, Breite, Höhe in Visualizer-Pixeln für Monitor $i
; $aRects[0][0] = Anzahl der Monitore
; Zeichnen und Treffer-Test verwenden damit exakt dieselbe Geometrie.
Func _BuildVisualLayout(ByRef $aRects)
    $aRects = 0
    If Not IsArray($g_aMonitors) Then Return False
    If $g_aMonitors[0][0] = 0 Then Return False

    Local $iCount = $g_aMonitors[0][0]

    ; Gesamtfläche der Monitore
    Local $iMinX = $g_aMonitors[1][2], $iMinY = $g_aMonitors[1][3]
    Local $iMaxX = $iMinX + $g_aMonitors[1][0], $iMaxY = $iMinY + $g_aMonitors[1][1]
    For $i = 2 To $iCount
        If $g_aMonitors[$i][2] < $iMinX Then $iMinX = $g_aMonitors[$i][2]
        If $g_aMonitors[$i][3] < $iMinY Then $iMinY = $g_aMonitors[$i][3]
        If $g_aMonitors[$i][2] + $g_aMonitors[$i][0] > $iMaxX Then $iMaxX = $g_aMonitors[$i][2] + $g_aMonitors[$i][0]
        If $g_aMonitors[$i][3] + $g_aMonitors[$i][1] > $iMaxY Then $iMaxY = $g_aMonitors[$i][3] + $g_aMonitors[$i][1]
    Next

    Local $iTotalWidth = $iMaxX - $iMinX
    Local $iTotalHeight = $iMaxY - $iMinY

    Local $iMapTop = 0, $iMapBottom = 0
    _GetVisualMapBand($iMapTop, $iMapBottom)

    ; Der kleinere Faktor passt die Fläche zwischen die Ränder der Karte
    Local $fScaleX = ($iTotalWidth > 0) ? (($g_iVisWidth - 2 * $VIS_MARGIN) / $iTotalWidth) : 1.0
    Local $fScaleY = ($iTotalHeight > 0) ? (($iMapBottom - $iMapTop) / $iTotalHeight) : 1.0

    $g_fScale = ($fScaleX < $fScaleY) ? $fScaleX : $fScaleY
    If $g_fScale < $VIS_MIN_SCALE Then $g_fScale = $VIS_MIN_SCALE
    If $g_fScale > $VIS_MAX_SCALE Then $g_fScale = $VIS_MAX_SCALE

    ; Karte mittig in ihre Fläche legen
    Local $fOffsetX = ($g_iVisWidth - $iTotalWidth * $g_fScale) / 2
    Local $fOffsetY = $iMapTop + (($iMapBottom - $iMapTop) - $iTotalHeight * $g_fScale) / 2

    Local $aResult[$iCount + 1][4] ; [x, y, w, h]
    $aResult[0][0] = $iCount

    For $i = 1 To $iCount
        $aResult[$i][0] = $fOffsetX + (($g_aMonitors[$i][2] - $iMinX) * $g_fScale)
        $aResult[$i][1] = $fOffsetY + (($g_aMonitors[$i][3] - $iMinY) * $g_fScale)
        $aResult[$i][2] = $g_aMonitors[$i][0] * $g_fScale
        $aResult[$i][3] = $g_aMonitors[$i][1] * $g_fScale
    Next

    $aRects = $aResult
    Return True
EndFunc

; Ermittelt welcher Monitor an einem Visualizer-Punkt liegt
Func _GetMonitorAtVisualizerPoint($iClickX, $iClickY)
    Local $aRects = 0
    If Not _BuildVisualLayout($aRects) Then Return 0

    ; Rückwärts prüfen, damit bei Überlappung der zuletzt gezeichnete gewinnt
    For $i = $aRects[0][0] To 1 Step -1
        If $iClickX >= $aRects[$i][0] And $iClickX <= $aRects[$i][0] + $aRects[$i][2] And _
           $iClickY >= $aRects[$i][1] And $iClickY <= $aRects[$i][1] + $aRects[$i][3] Then
            Return $i
        EndIf
    Next

    Return 0
EndFunc

; Zeilen der Legende: drei Monitore teilen sich eine Zeile
Func _GetLegendRows($iCount)
    If $iCount <= 0 Then Return 0
    Return Int(($iCount + $VIS_LEGEND_COLUMNS - 1) / $VIS_LEGEND_COLUMNS)
EndFunc

; Die Zeilen, die die Karte belegen darf: unter dem Untertitel, über Hinweis
; und Legende. Mehr Monitore bedeuten mehr Legendenzeilen und eine kleinere Karte.
Func _GetVisualMapBand(ByRef $iTop, ByRef $iBottom)
    Local $iRows = 0
    If IsArray($g_aMonitors) Then $iRows = _GetLegendRows($g_aMonitors[0][0])

    $iTop = $VIS_MAP_TOP
    $iBottom = $g_iVisHeight - $VIS_FOOTER_PAD - $iRows * $VIS_LEGEND_ROW_HEIGHT - $VIS_HINT_HEIGHT
EndFunc

; Rechteck des Info-Buttons (X, Y, Breite, Höhe): oben rechts neben dem
; Titel, über der Karte - so verdeckt er weder Monitor noch Legende.
Func _GetInfoButtonRect()
    Local $aRect[4] = [$g_iVisWidth - $VIS_MARGIN - $VIS_INFO_WIDTH, $VIS_INFO_TOP, $VIS_INFO_WIDTH, $VIS_INFO_HEIGHT]
    Return $aRect
EndFunc

; Rechteck, in dem das Slider-Fenster gezeichnet wird (X, Y, Breite, Höhe).
; $aRect ist der gezeichnete Monitor, die relativen Werte beschreiben das
; echte Fenster auf dem echten Monitor. Ein geparktes Fenster ($sParkedSide =
; Left, Right, Top oder Bottom) sitzt an dieser Kante. Immer innerhalb des
; Monitors: außerhalb überdeckte der Marker einen Nachbarn oder die Legende,
; und niemand sah, zu welchem Monitor er gehört.
Func _GetWindowMarkerRect($aRect, $fRelX, $fRelY, $fRelW, $fRelH, $sParkedSide)
    Local $iRectX = $aRect[0], $iRectY = $aRect[1], $iRectW = $aRect[2], $iRectH = $aRect[3]

    Local $iW = $fRelW * $iRectW
    Local $iH = $fRelH * $iRectH
    If $iW > $iRectW Then $iW = $iRectW
    If $iH > $iRectH Then $iH = $iRectH

    Local $iX = $iRectX + ($fRelX * $iRectW)
    Local $iY = $iRectY + ($fRelY * $iRectH)
    Switch $sParkedSide
        Case $POS_LEFT
            $iX = $iRectX
        Case $POS_RIGHT
            $iX = $iRectX + $iRectW - $iW
        Case $POS_TOP
            $iY = $iRectY
        Case $POS_BOTTOM
            $iY = $iRectY + $iRectH - $iH
    EndSwitch
    If $iX < $iRectX Then $iX = $iRectX
    If $iY < $iRectY Then $iY = $iRectY
    If $iX + $iW > $iRectX + $iRectW Then $iX = $iRectX + $iRectW - $iW
    If $iY + $iH > $iRectY + $iRectH Then $iY = $iRectY + $iRectH - $iH

    Local $aMarker[4] = [$iX, $iY, $iW, $iH]
    Return $aMarker
EndFunc

; Der Streifen eines geparkten Fensters, der auf dem Monitor sichtbar bleibt:
; $fVisible ist die echte Breite des Randes in Karten-Pixeln. Mindestens zwei
; Pixel, damit er in jeder Karten-Größe zu sehen ist, nie breiter als der Marker.
Func _GetVisibleSliverRect($aMarker, $sParkedSide, $fVisible)
    Local $fPixels = $fVisible
    If $fPixels < 2 Then $fPixels = 2

    Local $aSliver[4] = [$aMarker[0], $aMarker[1], $aMarker[2], $aMarker[3]]
    Switch $sParkedSide
        Case $POS_LEFT, $POS_RIGHT
            If $fPixels > $aMarker[2] Then $fPixels = $aMarker[2]
            $aSliver[0] = $aMarker[0]
            If $sParkedSide = $POS_RIGHT Then $aSliver[0] = $aMarker[0] + $aMarker[2] - $fPixels
            $aSliver[2] = $fPixels
        Case Else
            If $fPixels > $aMarker[3] Then $fPixels = $aMarker[3]
            $aSliver[1] = $aMarker[1]
            If $sParkedSide = $POS_BOTTOM Then $aSliver[1] = $aMarker[1] + $aMarker[3] - $fPixels
            $aSliver[3] = $fPixels
    EndSwitch
    Return $aSliver
EndFunc

; Der Punkt eines geparkten Fensters, der auf seinem Monitor liegt: das letzte
; Pixel der Kante, die sichtbar bleibt. Die Mitte des Fensters hängt über den
; Nachbarn, wenn der an die Parkkante grenzt - von dort gehört das Fenster zu
; dem falschen Monitor.
; Gibt [X, Y] zurück.
Func _GetParkEdgePoint($aPos, $sParkedSide)
    Local $iX = $aPos[0] + $aPos[2] / 2
    Local $iY = $aPos[1] + $aPos[3] / 2
    Switch $sParkedSide
        Case $POS_LEFT
            $iX = $aPos[0] + $aPos[2] - 1
        Case $POS_RIGHT
            $iX = $aPos[0]
        Case $POS_TOP
            $iY = $aPos[1] + $aPos[3] - 1
        Case $POS_BOTTOM
            $iY = $aPos[1]
    EndSwitch

    Local $aPoint[2] = [$iX, $iY]
    Return $aPoint
EndFunc
