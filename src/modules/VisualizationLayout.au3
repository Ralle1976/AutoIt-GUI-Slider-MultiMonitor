#include-once
#include "..\includes\GlobalVars.au3"
#include "..\includes\Constants.au3"
#include "MonitorDetection.au3"
#include "DpiAwareness.au3"
#include "Logging.au3"

; ==========================================
; Visualizer Layout & DPI-Skalierung
; ==========================================
; Enthält die Geometrie des Visualizers: Skalierungsberechnung, DPI-Erkennung,
; Aufbau des gezeichneten Monitor-Layouts und den Treffer-Test für Klicks.

Global $g_hVisualizerGUI = 0
Global $g_hGraphics = 0
Global $g_hBitmap = 0
Global $g_hBackBuffer = 0
Global $g_iVisWidth = 600
Global $g_iVisHeight = 400
Global $g_fScale = 0.1  ; Skalierungsfaktor für die Darstellung

; Monitor-Skalierungsfaktoren (Index = Monitor, 1-basiert)
Global $g_aMonitorScaling[$MAX_MONITORS + 1]

; Hover-Status
Global $g_iHoveredMonitor = 0
Global $g_iLastHoveredMonitor = 0

; Berechnet den optimalen Skalierungsfaktor
Func _CalculateScale()
    If Not IsArray($g_aMonitors) Then
        _LogError("_CalculateScale: Keine Monitor-Daten verfügbar")
        Return
    EndIf
    If $g_aMonitors[0][0] = 0 Then
        _LogError("_CalculateScale: Keine Monitor-Daten verfügbar")
        Return
    EndIf

    ; Berechne DPI-Skalierung für jeden Monitor
    _CalculateMonitorScaling()

    ; Finde die Gesamtgröße aller Monitore
    Local $iMinX = 99999, $iMinY = 99999
    Local $iMaxX = -99999, $iMaxY = -99999

    For $i = 1 To $g_aMonitors[0][0]
        If $g_aMonitors[$i][2] < $iMinX Then $iMinX = $g_aMonitors[$i][2]
        If $g_aMonitors[$i][3] < $iMinY Then $iMinY = $g_aMonitors[$i][3]
        If $g_aMonitors[$i][2] + $g_aMonitors[$i][0] > $iMaxX Then $iMaxX = $g_aMonitors[$i][2] + $g_aMonitors[$i][0]
        If $g_aMonitors[$i][3] + $g_aMonitors[$i][1] > $iMaxY Then $iMaxY = $g_aMonitors[$i][3] + $g_aMonitors[$i][1]
    Next

    Local $iTotalWidth = $iMaxX - $iMinX
    Local $iTotalHeight = $iMaxY - $iMinY

    ; Skalierung mit mehr Rand berechnen (Windows 11 Style)
    Local $iAvailableWidth = $g_iVisWidth - 80   ; 40px Rand links und rechts
    Local $iAvailableHeight = $g_iVisHeight - 120  ; 60px oben und unten

    Local $fScaleX = ($iTotalWidth > 0) ? ($iAvailableWidth / $iTotalWidth) : 1.0
    Local $fScaleY = ($iTotalHeight > 0) ? ($iAvailableHeight / $iTotalHeight) : 1.0

    $g_fScale = ($fScaleX < $fScaleY) ? $fScaleX : $fScaleY

    ; Begrenze Skalierung
    If $g_fScale < 0.05 Then $g_fScale = 0.05
    If $g_fScale > 2.0 Then $g_fScale = 2.0  ; Nicht zu groß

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

; Faktor zwischen dem Monitor-Rechteck und der für die Zeichnung verwendeten
; Größe - Geometrie und Beschriftung verwenden denselben.
; In einem per-monitor-aware Prozess sind die Rechtecke bereits physisch: die
; DPI-Skalierung steht dann nur in der Beschriftung, als Faktor würde sie
; jeden skalierten Monitor um genau seinen Scale-Faktor überzeichnen.
; Außerhalb dieses Modus liefert die DPI-Abfrage für alle Monitore denselben
; Wert - der Faktor ist einheitlich und ändert keine Proportion.
Func _GetMonitorDrawScale($iMonitor)
    If $g_iDpiAwarenessMode = $DPI_AWARENESS_PER_MONITOR Then Return 1.0
    If $g_iDpiAwarenessMode = $DPI_AWARENESS_PER_MONITOR_V2 Then Return 1.0

    Local $fScale = $g_aMonitorScaling[$iMonitor]
    If $fScale <= 0 Then Return 1.0
    Return $fScale
EndFunc

; Baut das im Visualizer gezeichnete Layout auf.
; $aRects[$i][0..3] = X, Y, Breite, Höhe in Visualizer-Pixeln für Monitor $i
; $aRects[0][0] = Anzahl der Monitore
; Zeichnen und Treffer-Test verwenden damit exakt dieselbe Geometrie.
Func _BuildVisualLayout(ByRef $aRects)
    $aRects = 0
    If Not IsArray($g_aMonitors) Then Return False
    If $g_aMonitors[0][0] = 0 Then Return False

    Local $iCount = $g_aMonitors[0][0]

    ; Monitore in der Größe, in der sie gezeichnet werden
    Local $aPhysicalMonitors[$iCount + 1][6] ; [width, height, x, y, scaling, effective_index]
    $aPhysicalMonitors[0][0] = $iCount

    For $i = 1 To $iCount
        Local $fScale = _GetMonitorDrawScale($i)
        $aPhysicalMonitors[$i][0] = Int($g_aMonitors[$i][0] * $fScale) ; Physische Breite
        $aPhysicalMonitors[$i][1] = Int($g_aMonitors[$i][1] * $fScale) ; Physische Höhe
        $aPhysicalMonitors[$i][2] = $g_aMonitors[$i][2]
        $aPhysicalMonitors[$i][3] = $g_aMonitors[$i][3]
        $aPhysicalMonitors[$i][4] = $fScale
        $aPhysicalMonitors[$i][5] = $i
    Next

    _RepositionMonitorsSequentially($aPhysicalMonitors)

    ; Gesamtgröße der physischen Monitore
    Local $iMinX = 999999, $iMinY = 999999
    Local $iMaxX = -999999, $iMaxY = -999999

    For $i = 1 To $iCount
        If $aPhysicalMonitors[$i][2] < $iMinX Then $iMinX = $aPhysicalMonitors[$i][2]
        If $aPhysicalMonitors[$i][3] < $iMinY Then $iMinY = $aPhysicalMonitors[$i][3]
        If $aPhysicalMonitors[$i][2] + $aPhysicalMonitors[$i][0] > $iMaxX Then $iMaxX = $aPhysicalMonitors[$i][2] + $aPhysicalMonitors[$i][0]
        If $aPhysicalMonitors[$i][3] + $aPhysicalMonitors[$i][1] > $iMaxY Then $iMaxY = $aPhysicalMonitors[$i][3] + $aPhysicalMonitors[$i][1]
    Next

    Local $iTotalWidth = $iMaxX - $iMinX
    Local $iTotalHeight = $iMaxY - $iMinY

    ; Skalierung für Visualizer berechnen
    Local $iAvailableWidth = $g_iVisWidth - 80
    Local $iAvailableHeight = $g_iVisHeight - 120
    Local $fScaleX = ($iTotalWidth > 0) ? ($iAvailableWidth / $iTotalWidth) : 1.0
    Local $fScaleY = ($iTotalHeight > 0) ? ($iAvailableHeight / $iTotalHeight) : 1.0
    $g_fScale = ($fScaleX < $fScaleY) ? $fScaleX : $fScaleY

    ; Begrenze Skalierung
    If $g_fScale < 0.05 Then $g_fScale = 0.05
    If $g_fScale > 2.0 Then $g_fScale = 2.0

    ; Zentriere das Layout
    Local $iScaledWidth = $iTotalWidth * $g_fScale
    Local $iScaledHeight = $iTotalHeight * $g_fScale
    Local $iOffsetX = ($g_iVisWidth - $iScaledWidth) / 2
    Local $iOffsetY = 80 + (($g_iVisHeight - 160) - $iScaledHeight) / 2

    ; Rechtecke je Monitor-Index
    Local $aResult[$iCount + 1][5] ; [x, y, w, h, originalIndex]
    $aResult[0][0] = $iCount

    For $i = 1 To $iCount
        Local $iOriginalIndex = $aPhysicalMonitors[$i][5]
        $aResult[$iOriginalIndex][0] = $iOffsetX + (($aPhysicalMonitors[$i][2] - $iMinX) * $g_fScale)
        $aResult[$iOriginalIndex][1] = $iOffsetY + (($aPhysicalMonitors[$i][3] - $iMinY) * $g_fScale)
        $aResult[$iOriginalIndex][2] = $aPhysicalMonitors[$i][0] * $g_fScale
        $aResult[$iOriginalIndex][3] = $aPhysicalMonitors[$i][1] * $g_fScale
        $aResult[$iOriginalIndex][4] = $iOriginalIndex
    Next

    $aRects = $aResult
    Return True
EndFunc

; Repositioniert Monitore für Windows-exakte Darstellung
Func _RepositionMonitorsSequentially(ByRef $aPhysicalMonitors)
    If $aPhysicalMonitors[0][0] <= 1 Then Return

    ; Y-Position: originale Windows-Y-Position beibehalten (relative Ausrichtung)
    For $i = 1 To $aPhysicalMonitors[0][0]
        Local $iOriginalIndex = $aPhysicalMonitors[$i][5]
        $aPhysicalMonitors[$i][3] = $g_aMonitors[$iOriginalIndex][3]
    Next

    ; Sortiere Monitore nach X-Position für korrekte horizontale Anordnung
    For $i = 1 To $aPhysicalMonitors[0][0] - 1
        For $j = $i + 1 To $aPhysicalMonitors[0][0]
            Local $iOriginalIndexI = $aPhysicalMonitors[$i][5]
            Local $iOriginalIndexJ = $aPhysicalMonitors[$j][5]
            If $g_aMonitors[$iOriginalIndexI][2] > $g_aMonitors[$iOriginalIndexJ][2] Then
                ; Tausche Monitore
                For $k = 0 To 5
                    Local $temp = $aPhysicalMonitors[$i][$k]
                    $aPhysicalMonitors[$i][$k] = $aPhysicalMonitors[$j][$k]
                    $aPhysicalMonitors[$j][$k] = $temp
                Next
            EndIf
        Next
    Next

    ; Repositioniere X-Koordinaten sequenziell ohne Lücken
    Local $iCurrentX = 0

    For $i = 1 To $aPhysicalMonitors[0][0]
        $aPhysicalMonitors[$i][2] = $iCurrentX
        $iCurrentX += $aPhysicalMonitors[$i][0] ; Nächster Monitor direkt anschließend
    Next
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
