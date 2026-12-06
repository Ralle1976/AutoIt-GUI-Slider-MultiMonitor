#include-once
#include <GDIPlus.au3>
#include <Math.au3>
#include "..\includes\GlobalVars.au3"
#include "..\includes\Constants.au3"
#include "Logging.au3"
#include "VisualizationLayout.au3"

; ==========================================
; Windows 11 Style Monitor Visualisierung - Zeichnen
; ==========================================
; Alle GDI+-Zeichenoperationen: Titel, die Karte mit den Monitor-Rechtecken
; und dem Marker des Slider-Fensters, Hinweis, Legende und Info-Button.
; Ressourcen werden in jeder Funktion direkt wieder freigegeben; die
; Font-Familie wird EINMAL erzeugt und in _CloseVisualization() über
; _ReleaseFontFamily() freigegeben.
; Die Koordinaten der Formen sind Einheiten des Layouts
; (VisualizationLayout.au3), nicht Pixel des Fensters - die
; Welt-Transformation in Visualization.au3 streckt sie. Schriften entstehen
; nur in Pixeln (_CreateVisualizerFont): In Punkt rechnet GDI+ sie über das
; DPI des Prozesses um, und bei 200 % Anzeigeskalierung war jeder Text
; doppelt so groß wie sein Platz im Layout. Texte zeichnet _DrawVisualizerText
; in Pixeln, ohne die Transformation.

; Windows 11 Farben
Global Const $COLOR_WIN11_BG = 0xFFF3F3F3        ; Heller Hintergrund
Global Const $COLOR_WIN11_MONITOR = 0xFF0078D4   ; Windows Blau
Global Const $COLOR_WIN11_SELECTED = 0xFF005A9E  ; Dunkleres Blau für Auswahl
Global Const $COLOR_WIN11_BORDER = 0xFFD6D6D6    ; Monitor-Rand
Global Const $COLOR_WIN11_SHADOW = 0x20000000    ; Leichter Schatten
Global Const $COLOR_WIN11_SUBTITLE = 0xFF666666  ; Grauer Text
Global Const $COLOR_MARKER_IN = 0xFF00AA00       ; Rahmen: Fenster liegt im Monitor
Global Const $COLOR_MARKER_IN_FILL = 0x8000FF00
Global Const $COLOR_MARKER_OUT = 0xFFFF6600      ; Rahmen: Fenster ausgefahren
Global Const $COLOR_MARKER_OUT_FILL = 0x80FFA500
Global Const $COLOR_MARKER_EDGE = 0xFFFFD400     ; Sichtbarer Rand des Fensters

; Gecachte GDI+ Font-Familie (wird genau einmal erzeugt und einmal freigegeben)
Global $g_hFontFamilyUI = 0

; Liefert die gecachte Font-Familie (kein Leak pro Frame)
Func _GetFontFamily()
    If $g_hFontFamilyUI = 0 Then $g_hFontFamilyUI = _GDIPlus_FontFamilyCreate("Segoe UI")
    Return $g_hFontFamilyUI
EndFunc

; Gibt die gecachte Font-Familie wieder frei
Func _ReleaseFontFamily()
    If $g_hFontFamilyUI <> 0 Then
        _GDIPlus_FontFamilyDispose($g_hFontFamilyUI)
        $g_hFontFamilyUI = 0
    EndIf
EndFunc

; Eine Schrift des Visualizers. $iPoints ist die Größe, die das Layout für
; die Schrift plant - wie GDI+ sie bei 100 % Anzeigeskalierung zeichnet.
; GdipCreateFont bekommt sie aber in Pixeln: In Punkt gerechnet wächst der
; Text mit dem DPI des Prozesses. Die Einheit Pixel gibt keine UDF des
; Standard-Include her, deshalb der direkte Aufruf (2 = UnitPixel).
Func _CreateVisualizerFont($iPoints, $iStyle)
    Local $aFont = DllCall($__g_hGDIPDll, "int", "GdipCreateFont", "handle", _GetFontFamily(), _
                           "float", $iPoints * 4 / 3, "int", $iStyle, "int", 2, "handle*", 0)
    If @error Then Return 0
    If $aFont[0] <> 0 Then Return 0
    Return $aFont[5]
EndFunc

; Zeichnet einen Text des Visualizers: Rechteck und Schriftgröße kommen in
; Einheiten des Layouts, gezeichnet wird in Pixeln des Bildes - mit der
; Schrift in der Größe des Faktors und ohne die Welt-Transformation. So nimmt
; der Text bei jeder Anzeigeskalierung denselben Platz im Layout ein.
Func _DrawVisualizerText($sText, $iSize, $iStyle, $iX, $iY, $iW, $iH, $hFormat, $hBrush)
    Local $hFont = _CreateVisualizerFont($iSize * $g_fVisFactor, $iStyle)
    If $hFont = 0 Then Return

    Local $tLayout = _GDIPlus_RectFCreate($iX * $g_fVisFactor, $iY * $g_fVisFactor, _
                                          $iW * $g_fVisFactor, $iH * $g_fVisFactor)
    _GDIPlus_GraphicsSetTransform($g_hBackBuffer, $g_hVisIdentityMatrix)
    _GDIPlus_GraphicsDrawStringEx($g_hBackBuffer, $sText, $hFont, $tLayout, $hFormat, $hBrush)
    _GDIPlus_GraphicsSetTransform($g_hBackBuffer, $g_hVisScaleMatrix)
    _GDIPlus_FontDispose($hFont)
EndFunc

; Zeichnet die Windows 11 Style Visualisierung
Func _DrawVisualization()
    If Not IsHWnd($g_hVisualizerGUI) Then Return
    If $g_hBackBuffer = 0 Or $g_hGraphics = 0 Or $g_hBitmap = 0 Then Return
    If $g_hPresentBitmap = 0 Or $g_hPresentGraphics = 0 Then Return

    ; Clear background mit Windows 11 Farbe
    _GDIPlus_GraphicsClear($g_hBackBuffer, $COLOR_WIN11_BG)

    _DrawTitle()
    _DrawMonitors()
    _DrawGUIWindow()
    _DrawMonitorLegend()
    _DrawInfoButton()

    ; Erst wird der fertige Frame das gezeigte Bild, dann kommt dieses auf den
    ; Bildschirm: Was auf ein Neuzeichnen wartet (_OnVisualizerEraseBkgnd in
    ; Visualization.au3), zeigt immer ein ganzes Bild
    _GDIPlus_GraphicsDrawImage($g_hPresentGraphics, $g_hBitmap, 0, 0)
    _GDIPlus_GraphicsDrawImage($g_hGraphics, $g_hPresentBitmap, 0, 0)
EndFunc

; Zeichnet den Titel im Windows 11 Style
Func _DrawTitle()
    Local $aInfo = _GetInfoButtonRect()

    Local $hBrush = _GDIPlus_BrushCreateSolid(0xFF000000) ; Schwarz
    Local $hBrushGray = _GDIPlus_BrushCreateSolid($COLOR_WIN11_SUBTITLE)
    Local $hFormat = _GDIPlus_StringFormatCreate()

    ; Der Text endet vor dem Info-Button
    Local $iTextWidth = $aInfo[0] - $VIS_MARGIN - 12

    _DrawVisualizerText("Anzeigeeinstellungen", 14, 0, $VIS_MARGIN, 20, $iTextWidth, 30, $hFormat, $hBrush)

    ; Untertitel
    _DrawVisualizerText("Monitor-Layout", 11, 0, $VIS_MARGIN, 45, $iTextWidth, 20, $hFormat, $hBrushGray)

    _GDIPlus_BrushDispose($hBrush)
    _GDIPlus_BrushDispose($hBrushGray)
    _GDIPlus_StringFormatDispose($hFormat)
EndFunc

; Zeichnet alle Monitore im Windows 11 Style - in der Anordnung, die Windows hat
Func _DrawMonitors()
    Local $aRects = 0
    If Not _BuildVisualLayout($aRects) Then Return

    ; Alle Schatten zuerst: Ein Schatten ragt zwei Pixel über seinen Monitor.
    ; Monitor für Monitor gezeichnet lag der eines späteren auf dem Nachbarn,
    ; der schon stand - an einer gemeinsamen Kante als dunkler Streifen.
    Local $hBrushShadow = _GDIPlus_BrushCreateSolid($COLOR_WIN11_SHADOW)
    For $i = 1 To $aRects[0][0]
        If $aRects[$i][2] > 0 And $aRects[$i][3] > 0 Then
            _GDIPlus_GraphicsFillRect($g_hBackBuffer, $aRects[$i][0] + 2, $aRects[$i][1] + 2, _
                                      $aRects[$i][2], $aRects[$i][3], $hBrushShadow)
        EndIf
    Next
    _GDIPlus_BrushDispose($hBrushShadow)

    For $i = 1 To $aRects[0][0]
        Local $iX = $aRects[$i][0]
        Local $iY = $aRects[$i][1]
        Local $iW = $aRects[$i][2]
        Local $iH = $aRects[$i][3]

        ; Zu kleine Rechtecke nicht zeichnen (verhindert GDI+-Fehler)
        If $iW <= 0 Or $iH <= 0 Then ContinueLoop

        ; Monitor-Farbe basierend auf Status
        Local $iMonitorColor = $COLOR_WIN11_MONITOR
        If $i = $g_iCurrentScreenNumber Then
            $iMonitorColor = $COLOR_WIN11_SELECTED
        ElseIf $i = $g_iHoveredMonitor Then
            $iMonitorColor = 0xFF1A86D8
        EndIf

        ; Zeichne Monitor-Rechteck mit abgerundeten Ecken
        _DrawRoundedRectangle($iX, $iY, $iW, $iH, 6, $iMonitorColor, $COLOR_WIN11_BORDER)
    Next

    ; Die Nummern weichen dem Marker des Slider-Fensters: Der wird erst als
    ; Nächstes gezeichnet, aber halbtransparent - eine Nummer in der Ecke,
    ; die das Fenster gerade einnimmt, sähe man durch ihn hindurch.
    Local $aMarker = _GetWindowMarker()
    Local $bMarker = IsArray($aMarker)
    If $bMarker Then _GDIPlus_GraphicsSetClipRect($g_hBackBuffer, $aMarker[0], $aMarker[1], _
                                                  $aMarker[2], $aMarker[3], 4)   ; 4 = ausgenommen

    For $i = 1 To $aRects[0][0]
        If $aRects[$i][2] > 0 And $aRects[$i][3] > 0 Then
            _DrawMonitorNumber($i, $aRects[$i][0], $aRects[$i][1], $aRects[$i][2], $aRects[$i][3])
        EndIf
    Next
    If $bMarker Then _GDIPlus_GraphicsResetClip($g_hBackBuffer)
EndFunc

; Zeichnet ein Rechteck mit abgerundeten Ecken
Func _DrawRoundedRectangle($iX, $iY, $iW, $iH, $iRadius, $iFillColor, $iBorderColor)
    ; Radius darf die halbe Kante nicht überschreiten
    If $iW > 0 And $iRadius > $iW / 2 Then $iRadius = Int($iW / 2)
    If $iH > 0 And $iRadius > $iH / 2 Then $iRadius = Int($iH / 2)
    If $iRadius < 0 Then $iRadius = 0

    ; Erstelle Pfad für abgerundete Ecken
    Local $hPath = _GDIPlus_PathCreate()

    ; Oben links
    _GDIPlus_PathAddArc($hPath, $iX, $iY, $iRadius * 2, $iRadius * 2, 180, 90)
    ; Oben rechts
    _GDIPlus_PathAddArc($hPath, $iX + $iW - $iRadius * 2, $iY, $iRadius * 2, $iRadius * 2, 270, 90)
    ; Unten rechts
    _GDIPlus_PathAddArc($hPath, $iX + $iW - $iRadius * 2, $iY + $iH - $iRadius * 2, $iRadius * 2, $iRadius * 2, 0, 90)
    ; Unten links
    _GDIPlus_PathAddArc($hPath, $iX, $iY + $iH - $iRadius * 2, $iRadius * 2, $iRadius * 2, 90, 90)

    _GDIPlus_PathCloseFigure($hPath)

    ; Fülle den Pfad
    Local $hBrush = _GDIPlus_BrushCreateSolid($iFillColor)
    _GDIPlus_GraphicsFillPath($g_hBackBuffer, $hPath, $hBrush)
    _GDIPlus_BrushDispose($hBrush)

    ; Zeichne Rand
    Local $hPen = _GDIPlus_PenCreate($iBorderColor, 1)
    _GDIPlus_GraphicsDrawPath($g_hBackBuffer, $hPath, $hPen)
    _GDIPlus_PenDispose($hPen)

    _GDIPlus_PathDispose($hPath)
EndFunc

; Zeichnet die große Monitor-Nummer oben links in ihrem Rechteck, so groß
; wie das Rechteck sie trägt. In der Mitte stand sie genau dort, wo der
; Marker eines zentrierten Fensters liegt, und ragte an ihm hervor.
; Auflösung und Skalierung stehen in der Legende.
Func _DrawMonitorNumber($iMonitor, $iX, $iY, $iW, $iH)
    Local $iEdge = _Min($iW, $iH)
    If $iEdge < 14 Then Return   ; die kleinste Schrift passt hier nicht hinein

    Local $iFontSize = Int($iEdge * 0.45)
    If $iFontSize < 11 Then $iFontSize = 11
    If $iFontSize > 60 Then $iFontSize = 60

    ; Text-Schatten für bessere Lesbarkeit
    Local $hBrushShadow = _GDIPlus_BrushCreateSolid(0x80000000)
    Local $hBrushText = _GDIPlus_BrushCreateSolid(0xFFFFFFFF)

    ; Ein neues Format beginnt links oben
    Local $hFormat = _GDIPlus_StringFormatCreate()

    ; Abstand der Ziffer von der Ecke: ein Zwölftel der kurzen Seite. Über
    ; einer Ziffer lässt Segoe UI rund 0,38 ihrer Größe frei - der Streifen
    ; geht vom Abstand ab, sonst stünde die Ziffer tiefer als links.
    Local $iPad = Int($iEdge / 12)
    If $iPad < 3 Then $iPad = 3
    Local $iTextY = $iY + $iPad - Int($iFontSize * 4 / 3 * 0.38)
    ; GDI+ schneidet Text am Rechteck ab, in das er gezeichnet wird. Das hier
    ; reicht bis zum unteren Rand und nimmt eine Zeile der Schrift auf: In
    ; einem kleinen Rechteck war die Ziffer unten und rechts abgeschnitten.
    ; Die Ziffer selbst bleibt immer im Rechteck des Monitors.
    Local $iRoomW = $iW - $iPad
    Local $iRoomH = $iH - 2 * $iPad
    If $iRoomH < $iFontSize * 2 Then $iRoomH = $iFontSize * 2

    _DrawVisualizerText(String($iMonitor), $iFontSize, 1, $iX + $iPad + 2, $iTextY + 2, $iRoomW, $iRoomH, $hFormat, $hBrushShadow)
    _DrawVisualizerText(String($iMonitor), $iFontSize, 1, $iX + $iPad, $iTextY, $iRoomW, $iRoomH, $hFormat, $hBrushText)

    _GDIPlus_BrushDispose($hBrushShadow)
    _GDIPlus_BrushDispose($hBrushText)
    _GDIPlus_StringFormatDispose($hFormat)
EndFunc

; Rechteck des Markers des Slider-Fensters in der Karte, mit der Nummer des
; Monitors, auf dem er liegt: [X, Y, Breite, Höhe, Monitor] - oder 0.
; Ausgefahren ist das der Monitor an der Parkkante: Die Mitte des Fensters
; hängt über den Nachbarn, wenn der an diese Kante grenzt.
Func _GetWindowMarker()
    If Not IsHWnd($g_hMainGUI) Then Return 0

    Local $aPos = WinGetPos($g_hMainGUI)
    If Not IsArray($aPos) Then Return 0

    Local $aRects = 0
    If Not _BuildVisualLayout($aRects) Then Return 0

    Local $iMonitor = 0
    If $g_bWindowIsOut Then
        Local $aPark = _GetParkEdgePoint($aPos, $g_sWindowIsAt)
        $iMonitor = _GetMonitorAtPoint($aPark[0], $aPark[1])
    Else
        $iMonitor = _GetMonitorAtPoint($aPos[0] + $aPos[2] / 2, $aPos[1] + $aPos[3] / 2)
    EndIf
    If $iMonitor < 1 Or $iMonitor > $aRects[0][0] Then $iMonitor = $g_iCurrentScreenNumber
    If $iMonitor < 1 Or $iMonitor > $aRects[0][0] Then Return 0

    Local $iMonWidth = $g_aMonitors[$iMonitor][0]
    Local $iMonHeight = $g_aMonitors[$iMonitor][1]
    If $iMonWidth <= 0 Or $iMonHeight <= 0 Then Return 0

    Local $sParkedSide = ""
    If $g_bWindowIsOut Then $sParkedSide = $g_sWindowIsAt

    Local $aRect[4] = [$aRects[$iMonitor][0], $aRects[$iMonitor][1], $aRects[$iMonitor][2], $aRects[$iMonitor][3]]
    Local $aMarker = _GetWindowMarkerRect($aRect, _
        ($aPos[0] - $g_aMonitors[$iMonitor][2]) / $iMonWidth, _
        ($aPos[1] - $g_aMonitors[$iMonitor][3]) / $iMonHeight, _
        $aPos[2] / $iMonWidth, $aPos[3] / $iMonHeight, $sParkedSide)

    Local $aWithMonitor[5] = [$aMarker[0], $aMarker[1], $aMarker[2], $aMarker[3], $iMonitor]
    Return $aWithMonitor
EndFunc

; Zeichnet das Slider-Fenster auf seinem Monitor: grün umrandet, solange es
; im Monitor liegt. Ausgefahren sitzt der orange Rahmen an der Kante, an der
; es parkt - der gelbe Streifen ist der Rand, der sichtbar bleibt.
Func _DrawGUIWindow()
    Local $aMarker = _GetWindowMarker()
    If Not IsArray($aMarker) Then Return

    Local $iFrameColor = $COLOR_MARKER_IN, $iFillColor = $COLOR_MARKER_IN_FILL
    If $g_bWindowIsOut Then
        $iFrameColor = $COLOR_MARKER_OUT
        $iFillColor = $COLOR_MARKER_OUT_FILL
    EndIf

    Local $hBrush = _GDIPlus_BrushCreateSolid($iFillColor)
    _GDIPlus_GraphicsFillRect($g_hBackBuffer, $aMarker[0], $aMarker[1], $aMarker[2], $aMarker[3], $hBrush)

    Local $hPen = _GDIPlus_PenCreate($iFrameColor, 2)
    _GDIPlus_GraphicsDrawRect($g_hBackBuffer, $aMarker[0], $aMarker[1], $aMarker[2], $aMarker[3], $hPen)
    _GDIPlus_PenDispose($hPen)

    ; Der sichtbare Rand liegt über dem Rahmen, damit er auch in einem
    ; schmalen Marker vollständig zu sehen ist
    If $g_bWindowIsOut Then
        Local $aEdge = _GetVisibleSliverRect($aMarker, $g_sWindowIsAt, $g_iVisibleEdgePixels * $g_fScale)
        Local $hBrushEdge = _GDIPlus_BrushCreateSolid($COLOR_MARKER_EDGE)
        _GDIPlus_GraphicsFillRect($g_hBackBuffer, $aEdge[0], $aEdge[1], $aEdge[2], $aEdge[3], $hBrushEdge)
        _GDIPlus_BrushDispose($hBrushEdge)
    EndIf

    _GDIPlus_BrushDispose($hBrush)
EndFunc

; Skalierung eines Monitors als Text für die Legende
Func _GetScaleText($iMonitor)
    Local $fScale = $g_aMonitorScaling[$iMonitor]
    If $fScale <= 0 Then $fScale = 1.0
    Return Round($fScale * 100) & " %"
EndFunc

; Zeichnet den Hinweis und die Legende unter der Karte: Nummer, Auflösung
; und Skalierung jedes Monitors. Auf den Rechtecken selbst überdeckte der
; Text in kleinen Rechtecken die Nummer.
Func _DrawMonitorLegend()
    Local $iCount = $g_aMonitors[0][0]
    Local $iRows = _GetLegendRows($iCount)
    If $iRows = 0 Then Return

    Local $hBrush = _GDIPlus_BrushCreateSolid(0xFF1A1A1A)
    Local $hBrushGray = _GDIPlus_BrushCreateSolid($COLOR_WIN11_SUBTITLE)
    Local $hBrushCurrent = _GDIPlus_BrushCreateSolid($COLOR_WIN11_SELECTED)
    Local $hFormat = _GDIPlus_StringFormatCreate()

    Local $iLegendTop = $g_iVisHeight - $VIS_FOOTER_PAD - $iRows * $VIS_LEGEND_ROW_HEIGHT
    Local $iTextWidth = $g_iVisWidth - 2 * $VIS_MARGIN

    _DrawVisualizerText("Grüner Rahmen: Slider-Fenster   ·   orange mit gelbem Rand: ausgefahren", _
                        8, 0, $VIS_MARGIN, $iLegendTop - $VIS_HINT_HEIGHT, $iTextWidth, $VIS_HINT_HEIGHT, $hFormat, $hBrushGray)

    Local $fColumnWidth = $iTextWidth / $VIS_LEGEND_COLUMNS
    For $i = 1 To $iCount
        Local $iRow = Int(($i - 1) / $VIS_LEGEND_COLUMNS)
        Local $iColumn = ($i - 1) - $iRow * $VIS_LEGEND_COLUMNS
        Local $iX = $VIS_MARGIN + $iColumn * $fColumnWidth
        Local $iY = $iLegendTop + $iRow * $VIS_LEGEND_ROW_HEIGHT
        Local $sText = $i & "   " & $g_aMonitors[$i][0] & " × " & $g_aMonitors[$i][1] & " · " & _GetScaleText($i)

        ; Der aktuelle Monitor in fett und in der Farbe der Auswahl
        Local $iStyle = 0, $hBrushLine = $hBrush
        If $i = $g_iCurrentScreenNumber Then
            $iStyle = 1
            $hBrushLine = $hBrushCurrent
        EndIf
        _DrawVisualizerText($sText, 9, $iStyle, $iX, $iY, $fColumnWidth, $VIS_LEGEND_ROW_HEIGHT, $hFormat, $hBrushLine)
    Next

    _GDIPlus_BrushDispose($hBrush)
    _GDIPlus_BrushDispose($hBrushGray)
    _GDIPlus_BrushDispose($hBrushCurrent)
    _GDIPlus_StringFormatDispose($hFormat)
EndFunc

; Zeichnet den Info-Button oben rechts
Func _DrawInfoButton()
    Local $aInfo = _GetInfoButtonRect()

    _DrawRoundedRectangle($aInfo[0], $aInfo[1], $aInfo[2], $aInfo[3], 4, 0xFFE5E5E5, 0xFFCCCCCC)

    Local $hBrush = _GDIPlus_BrushCreateSolid(0xFF000000)
    Local $hFormat = _GDIPlus_StringFormatCreate()
    _GDIPlus_StringFormatSetAlign($hFormat, 1)
    _GDIPlus_StringFormatSetLineAlign($hFormat, 1)

    _DrawVisualizerText("ℹ Info", 10, 0, $aInfo[0], $aInfo[1], $aInfo[2], $aInfo[3], $hFormat, $hBrush)

    _GDIPlus_BrushDispose($hBrush)
    _GDIPlus_StringFormatDispose($hFormat)
EndFunc
