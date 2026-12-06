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

; Zeichnet die Windows 11 Style Visualisierung
Func _DrawVisualization()
    If Not IsHWnd($g_hVisualizerGUI) Then Return
    If $g_hBackBuffer = 0 Or $g_hGraphics = 0 Or $g_hBitmap = 0 Then Return

    ; Clear background mit Windows 11 Farbe
    _GDIPlus_GraphicsClear($g_hBackBuffer, $COLOR_WIN11_BG)

    _DrawTitle()
    _DrawMonitors()
    _DrawGUIWindow()
    _DrawMonitorLegend()
    _DrawInfoButton()

    ; Buffer auf Bildschirm kopieren
    _GDIPlus_GraphicsDrawImage($g_hGraphics, $g_hBitmap, 0, 0)
EndFunc

; Zeichnet den Titel im Windows 11 Style
Func _DrawTitle()
    Local $aInfo = _GetInfoButtonRect()

    Local $hFamily = _GetFontFamily()
    Local $hBrush = _GDIPlus_BrushCreateSolid(0xFF000000) ; Schwarz
    Local $hBrushGray = _GDIPlus_BrushCreateSolid($COLOR_WIN11_SUBTITLE)
    Local $hFont = _GDIPlus_FontCreate($hFamily, 14, 0)
    Local $hFontSmall = _GDIPlus_FontCreate($hFamily, 11, 0)
    Local $hFormat = _GDIPlus_StringFormatCreate()

    ; Der Text endet vor dem Info-Button
    Local $iTextWidth = $aInfo[0] - $VIS_MARGIN - 12

    Local $tLayout = _GDIPlus_RectFCreate($VIS_MARGIN, 20, $iTextWidth, 30)
    _GDIPlus_GraphicsDrawStringEx($g_hBackBuffer, "Anzeigeeinstellungen", $hFont, $tLayout, $hFormat, $hBrush)

    ; Untertitel
    $tLayout = _GDIPlus_RectFCreate($VIS_MARGIN, 45, $iTextWidth, 20)
    _GDIPlus_GraphicsDrawStringEx($g_hBackBuffer, "Monitor-Layout", $hFontSmall, $tLayout, $hFormat, $hBrushGray)

    _GDIPlus_BrushDispose($hBrush)
    _GDIPlus_BrushDispose($hBrushGray)
    _GDIPlus_FontDispose($hFont)
    _GDIPlus_FontDispose($hFontSmall)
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

        ; Zeichne große Monitor-Nummer
        _DrawMonitorNumber($i, $iX, $iY, $iW, $iH)
    Next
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

; Zeichnet die große Monitor-Nummer, so groß wie das Rechteck sie trägt.
; Auflösung und Skalierung stehen in der Legende.
Func _DrawMonitorNumber($iMonitor, $iX, $iY, $iW, $iH)
    Local $iEdge = _Min($iW, $iH)
    If $iEdge < 14 Then Return   ; die kleinste Schrift passt hier nicht hinein

    Local $iFontSize = Int($iEdge * 0.45)
    If $iFontSize < 11 Then $iFontSize = 11
    If $iFontSize > 60 Then $iFontSize = 60

    Local $hFont = _GDIPlus_FontCreate(_GetFontFamily(), $iFontSize, 1)

    ; Text-Schatten für bessere Lesbarkeit
    Local $hBrushShadow = _GDIPlus_BrushCreateSolid(0x80000000)
    Local $hBrushText = _GDIPlus_BrushCreateSolid(0xFFFFFFFF)

    Local $hFormat = _GDIPlus_StringFormatCreate()
    _GDIPlus_StringFormatSetAlign($hFormat, 1)      ; Center horizontal
    _GDIPlus_StringFormatSetLineAlign($hFormat, 1)  ; Center vertical

    Local $tLayoutShadow = _GDIPlus_RectFCreate($iX + 2, $iY + 2, $iW, $iH)
    _GDIPlus_GraphicsDrawStringEx($g_hBackBuffer, String($iMonitor), $hFont, $tLayoutShadow, $hFormat, $hBrushShadow)

    Local $tLayout = _GDIPlus_RectFCreate($iX, $iY, $iW, $iH)
    _GDIPlus_GraphicsDrawStringEx($g_hBackBuffer, String($iMonitor), $hFont, $tLayout, $hFormat, $hBrushText)

    _GDIPlus_FontDispose($hFont)
    _GDIPlus_BrushDispose($hBrushShadow)
    _GDIPlus_BrushDispose($hBrushText)
    _GDIPlus_StringFormatDispose($hFormat)
EndFunc

; Zeichnet das Slider-Fenster auf seinem Monitor: grün umrandet, solange es
; im Monitor liegt. Ausgefahren sitzt der orange Rahmen an der Kante, an der
; es parkt - der gelbe Streifen ist der Rand, der sichtbar bleibt.
Func _DrawGUIWindow()
    If Not IsHWnd($g_hMainGUI) Then Return

    Local $aPos = WinGetPos($g_hMainGUI)
    If Not IsArray($aPos) Then Return

    Local $aRects = 0
    If Not _BuildVisualLayout($aRects) Then Return

    ; Monitor bestimmen, auf dem die GUI aktuell liegt. Ausgefahren ist es der
    ; an der Parkkante: Die Mitte des Fensters hängt über den Nachbarn, wenn
    ; der an diese Kante grenzt.
    Local $iMonitor = 0
    If $g_bWindowIsOut Then
        Local $aPark = _GetParkEdgePoint($aPos, $g_sWindowIsAt)
        $iMonitor = _GetMonitorAtPoint($aPark[0], $aPark[1])
    Else
        $iMonitor = _GetMonitorAtPoint($aPos[0] + $aPos[2] / 2, $aPos[1] + $aPos[3] / 2)
    EndIf
    If $iMonitor < 1 Or $iMonitor > $aRects[0][0] Then $iMonitor = $g_iCurrentScreenNumber
    If $iMonitor < 1 Or $iMonitor > $aRects[0][0] Then Return

    Local $iMonWidth = $g_aMonitors[$iMonitor][0]
    Local $iMonHeight = $g_aMonitors[$iMonitor][1]
    If $iMonWidth <= 0 Or $iMonHeight <= 0 Then Return

    Local $sParkedSide = ""
    If $g_bWindowIsOut Then $sParkedSide = $g_sWindowIsAt

    Local $aRect[4] = [$aRects[$iMonitor][0], $aRects[$iMonitor][1], $aRects[$iMonitor][2], $aRects[$iMonitor][3]]
    Local $aMarker = _GetWindowMarkerRect($aRect, _
        ($aPos[0] - $g_aMonitors[$iMonitor][2]) / $iMonWidth, _
        ($aPos[1] - $g_aMonitors[$iMonitor][3]) / $iMonHeight, _
        $aPos[2] / $iMonWidth, $aPos[3] / $iMonHeight, $sParkedSide)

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
        Local $aEdge = _GetVisibleSliverRect($aMarker, $sParkedSide, $g_iVisibleEdgePixels * $g_fScale)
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

    Local $hFamily = _GetFontFamily()
    Local $hFont = _GDIPlus_FontCreate($hFamily, 9, 0)
    Local $hFontBold = _GDIPlus_FontCreate($hFamily, 9, 1)
    Local $hFontHint = _GDIPlus_FontCreate($hFamily, 8, 0)
    Local $hBrush = _GDIPlus_BrushCreateSolid(0xFF1A1A1A)
    Local $hBrushGray = _GDIPlus_BrushCreateSolid($COLOR_WIN11_SUBTITLE)
    Local $hBrushCurrent = _GDIPlus_BrushCreateSolid($COLOR_WIN11_SELECTED)
    Local $hFormat = _GDIPlus_StringFormatCreate()

    Local $iLegendTop = $g_iVisHeight - $VIS_FOOTER_PAD - $iRows * $VIS_LEGEND_ROW_HEIGHT
    Local $iTextWidth = $g_iVisWidth - 2 * $VIS_MARGIN

    Local $tLayout = _GDIPlus_RectFCreate($VIS_MARGIN, $iLegendTop - $VIS_HINT_HEIGHT, $iTextWidth, $VIS_HINT_HEIGHT)
    _GDIPlus_GraphicsDrawStringEx($g_hBackBuffer, "Grüner Rahmen: Slider-Fenster   ·   orange mit gelbem Rand: ausgefahren", _
                                  $hFontHint, $tLayout, $hFormat, $hBrushGray)

    Local $fColumnWidth = $iTextWidth / $VIS_LEGEND_COLUMNS
    For $i = 1 To $iCount
        Local $iRow = Int(($i - 1) / $VIS_LEGEND_COLUMNS)
        Local $iColumn = ($i - 1) - $iRow * $VIS_LEGEND_COLUMNS
        Local $iX = $VIS_MARGIN + $iColumn * $fColumnWidth
        Local $iY = $iLegendTop + $iRow * $VIS_LEGEND_ROW_HEIGHT
        Local $sText = $i & "   " & $g_aMonitors[$i][0] & " × " & $g_aMonitors[$i][1] & " · " & _GetScaleText($i)

        $tLayout = _GDIPlus_RectFCreate($iX, $iY, $fColumnWidth, $VIS_LEGEND_ROW_HEIGHT)
        If $i = $g_iCurrentScreenNumber Then
            _GDIPlus_GraphicsDrawStringEx($g_hBackBuffer, $sText, $hFontBold, $tLayout, $hFormat, $hBrushCurrent)
        Else
            _GDIPlus_GraphicsDrawStringEx($g_hBackBuffer, $sText, $hFont, $tLayout, $hFormat, $hBrush)
        EndIf
    Next

    _GDIPlus_FontDispose($hFont)
    _GDIPlus_FontDispose($hFontBold)
    _GDIPlus_FontDispose($hFontHint)
    _GDIPlus_BrushDispose($hBrush)
    _GDIPlus_BrushDispose($hBrushGray)
    _GDIPlus_BrushDispose($hBrushCurrent)
    _GDIPlus_StringFormatDispose($hFormat)
EndFunc

; Zeichnet den Info-Button oben rechts
Func _DrawInfoButton()
    Local $aInfo = _GetInfoButtonRect()

    _DrawRoundedRectangle($aInfo[0], $aInfo[1], $aInfo[2], $aInfo[3], 4, 0xFFE5E5E5, 0xFFCCCCCC)

    Local $hFont = _GDIPlus_FontCreate(_GetFontFamily(), 10, 0)
    Local $hBrush = _GDIPlus_BrushCreateSolid(0xFF000000)
    Local $hFormat = _GDIPlus_StringFormatCreate()
    _GDIPlus_StringFormatSetAlign($hFormat, 1)
    _GDIPlus_StringFormatSetLineAlign($hFormat, 1)

    Local $tLayout = _GDIPlus_RectFCreate($aInfo[0], $aInfo[1], $aInfo[2], $aInfo[3])
    _GDIPlus_GraphicsDrawStringEx($g_hBackBuffer, "ℹ Info", $hFont, $tLayout, $hFormat, $hBrush)

    _GDIPlus_FontDispose($hFont)
    _GDIPlus_BrushDispose($hBrush)
    _GDIPlus_StringFormatDispose($hFormat)
EndFunc
