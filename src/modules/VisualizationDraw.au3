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
; Alle GDI+-Zeichenoperationen. Ressourcen werden in jeder Funktion direkt
; wieder freigegeben; die Font-Familie wird EINMAL erzeugt und in
; _CloseVisualization() über _ReleaseFontFamily() freigegeben.

; Windows 11 Farben
Global Const $COLOR_WIN11_BG = 0xFFF3F3F3        ; Heller Hintergrund
Global Const $COLOR_WIN11_MONITOR = 0xFF0078D4   ; Windows Blau
Global Const $COLOR_WIN11_SELECTED = 0xFF005A9E  ; Dunkleres Blau für Auswahl
Global Const $COLOR_WIN11_BORDER = 0xFFD6D6D6    ; Monitor-Rand
Global Const $COLOR_WIN11_TEXT = 0xFFFFFFFF      ; Weißer Text
Global Const $COLOR_WIN11_SHADOW = 0x20000000    ; Leichter Schatten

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

    ; Zeichne Titel
    _DrawTitle()

    ; Zeichne Monitore
    _DrawMonitors()

    ; Zeichne GUI-Position
    _DrawGUIWindow()

    ; Zeichne Info-Button
    _DrawInfoButton()

    ; Buffer auf Bildschirm kopieren
    _GDIPlus_GraphicsDrawImage($g_hGraphics, $g_hBitmap, 0, 0)
EndFunc

; Zeichnet den Titel im Windows 11 Style
Func _DrawTitle()
    Local $hFamily = _GetFontFamily()
    Local $hBrush = _GDIPlus_BrushCreateSolid(0xFF000000) ; Schwarz
    Local $hFont = _GDIPlus_FontCreate($hFamily, 14, 0)
    Local $hFormat = _GDIPlus_StringFormatCreate()

    Local $tLayout = _GDIPlus_RectFCreate(40, 20, $g_iVisWidth - 80, 30)
    _GDIPlus_GraphicsDrawStringEx($g_hBackBuffer, "Anzeigeeinstellungen", $hFont, $tLayout, $hFormat, $hBrush)

    ; Untertitel
    Local $hFontSmall = _GDIPlus_FontCreate($hFamily, 11, 0)
    Local $hBrushGray = _GDIPlus_BrushCreateSolid(0xFF666666)
    $tLayout = _GDIPlus_RectFCreate(40, 45, $g_iVisWidth - 80, 20)
    _GDIPlus_GraphicsDrawStringEx($g_hBackBuffer, "Monitor-Layout", $hFontSmall, $tLayout, $hFormat, $hBrushGray)

    _GDIPlus_BrushDispose($hBrush)
    _GDIPlus_BrushDispose($hBrushGray)
    _GDIPlus_FontDispose($hFont)
    _GDIPlus_FontDispose($hFontSmall)
    _GDIPlus_StringFormatDispose($hFormat)
EndFunc

; Zeichnet alle Monitore im Windows 11 Style - exakte Kopie der Windows-Anzeigeeinstellungen
Func _DrawMonitors()
    Local $aRects = 0
    If Not _BuildVisualLayout($aRects) Then Return

    For $iOriginalIndex = 1 To $aRects[0][0]
        Local $iX = $aRects[$iOriginalIndex][0]
        Local $iY = $aRects[$iOriginalIndex][1]
        Local $iW = $aRects[$iOriginalIndex][2]
        Local $iH = $aRects[$iOriginalIndex][3]

        ; Zu kleine Rechtecke nicht zeichnen (verhindert GDI+-Fehler)
        If $iW <= 0 Or $iH <= 0 Then ContinueLoop

        ; Zeichne Monitor-Schatten
        Local $hBrushShadow = _GDIPlus_BrushCreateSolid($COLOR_WIN11_SHADOW)
        _GDIPlus_GraphicsFillRect($g_hBackBuffer, $iX + 2, $iY + 2, $iW, $iH, $hBrushShadow)
        _GDIPlus_BrushDispose($hBrushShadow)

        ; Monitor-Farbe basierend auf Status
        Local $iMonitorColor = $COLOR_WIN11_MONITOR
        If $iOriginalIndex = $g_iCurrentScreenNumber Then
            $iMonitorColor = $COLOR_WIN11_SELECTED
        ElseIf $iOriginalIndex = $g_iHoveredMonitor Then
            $iMonitorColor = 0xFF1A86D8
        EndIf

        ; Zeichne Monitor-Rechteck mit abgerundeten Ecken
        _DrawRoundedRectangle($iX, $iY, $iW, $iH, 6, $iMonitorColor, $COLOR_WIN11_BORDER)

        ; Zeichne große Monitor-Nummer
        _DrawMonitorNumber($iOriginalIndex, $iX, $iY, $iW, $iH)

        ; Zeichne Auflösung mit physischen und effektiven Werten
        Local $fScaling = $g_aMonitorScaling[$iOriginalIndex]
        If $fScaling <= 0 Then $fScaling = 1.0

        _DrawMonitorResolutionDetailed($iOriginalIndex, $iX, $iY, $iW, $iH, _
                                       Int($g_aMonitors[$iOriginalIndex][0] * $fScaling), _
                                       Int($g_aMonitors[$iOriginalIndex][1] * $fScaling), _
                                       $fScaling)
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

; Zeichnet die große Monitor-Nummer mit verbesserter Lesbarkeit
Func _DrawMonitorNumber($iMonitor, $iX, $iY, $iW, $iH)
    ; Berechne Schriftgröße basierend auf Monitor-Größe - besser lesbar
    Local $iFontSize = Int(_Min($iW, $iH) * 0.3)  ; Etwas kleiner für bessere Proportionen
    If $iFontSize < 28 Then $iFontSize = 28      ; Mindestgröße erhöht
    If $iFontSize > 60 Then $iFontSize = 60      ; Maximalgröße reduziert

    ; Erstelle Font mit besserer Lesbarkeit
    Local $hFont = _GDIPlus_FontCreate(_GetFontFamily(), $iFontSize, 1)  ; Bold für bessere Lesbarkeit

    ; Text-Schatten für bessere Lesbarkeit
    Local $hBrushShadow = _GDIPlus_BrushCreateSolid(0x80000000)  ; Halbtransparenter Schatten
    Local $hBrushText = _GDIPlus_BrushCreateSolid(0xFFFFFFFF)    ; Weißer Text

    Local $hFormat = _GDIPlus_StringFormatCreate()
    _GDIPlus_StringFormatSetAlign($hFormat, 1)      ; Center horizontal
    _GDIPlus_StringFormatSetLineAlign($hFormat, 1)  ; Center vertical

    ; Zeichne Schatten (leicht versetzt)
    Local $tLayoutShadow = _GDIPlus_RectFCreate($iX + 2, $iY + 2, $iW, $iH)
    _GDIPlus_GraphicsDrawStringEx($g_hBackBuffer, String($iMonitor), $hFont, $tLayoutShadow, $hFormat, $hBrushShadow)

    ; Zeichne Haupttext
    Local $tLayout = _GDIPlus_RectFCreate($iX, $iY, $iW, $iH)
    _GDIPlus_GraphicsDrawStringEx($g_hBackBuffer, String($iMonitor), $hFont, $tLayout, $hFormat, $hBrushText)

    ; Cleanup
    _GDIPlus_FontDispose($hFont)
    _GDIPlus_BrushDispose($hBrushShadow)
    _GDIPlus_BrushDispose($hBrushText)
    _GDIPlus_StringFormatDispose($hFormat)
EndFunc

; Zeichnet die Monitor-Auflösung (Original-Version für Rückwärtskompatibilität)
Func _DrawMonitorResolution($iMonitor, $iX, $iY, $iW, $iH)
    Local $hFamily = _GetFontFamily()
    Local $hFontSmall = _GDIPlus_FontCreate($hFamily, 10, 0)
    Local $hFontTiny = _GDIPlus_FontCreate($hFamily, 8, 0)
    Local $hBrush = _GDIPlus_BrushCreateSolid(0xDDFFFFFF) ; Etwas transparenter
    Local $hBrushDim = _GDIPlus_BrushCreateSolid(0xAAFFFFFF) ; Noch transparenter
    Local $hFormat = _GDIPlus_StringFormatCreate()
    _GDIPlus_StringFormatSetAlign($hFormat, 1) ; Center

    ; Effektive Auflösung (das was Windows sieht)
    Local $sEffective = $g_aMonitors[$iMonitor][0] & " × " & $g_aMonitors[$iMonitor][1]

    ; Native/Physische Auflösung und Skalierung
    Local $sScaling = ""
    Local $sNative = ""
    If $g_aMonitorScaling[$iMonitor] > 1.0 Then
        ; Berechne native Auflösung
        Local $iNativeWidth = Int($g_aMonitors[$iMonitor][0] * $g_aMonitorScaling[$iMonitor])
        Local $iNativeHeight = Int($g_aMonitors[$iMonitor][1] * $g_aMonitorScaling[$iMonitor])

        $sScaling = Int($g_aMonitorScaling[$iMonitor] * 100) & "% Skalierung"
        $sNative = "Nativ: " & $iNativeWidth & " × " & $iNativeHeight
    Else
        $sScaling = "100% (keine Skalierung)"
    EndIf

    ; Zeichne die Informationen untereinander
    Local $iLineHeight = 15
    Local $iStartY = $iY + $iH - 50

    ; Zeile 1: Effektive Auflösung (größer)
    Local $tLayout = _GDIPlus_RectFCreate($iX, $iStartY, $iW, $iLineHeight)
    _GDIPlus_GraphicsDrawStringEx($g_hBackBuffer, $sEffective, $hFontSmall, $tLayout, $hFormat, $hBrush)

    ; Zeile 2: Skalierung
    $tLayout = _GDIPlus_RectFCreate($iX, $iStartY + $iLineHeight, $iW, $iLineHeight)
    _GDIPlus_GraphicsDrawStringEx($g_hBackBuffer, $sScaling, $hFontTiny, $tLayout, $hFormat, $hBrushDim)

    ; Zeile 3: Native Auflösung (wenn skaliert)
    If $sNative <> "" Then
        $tLayout = _GDIPlus_RectFCreate($iX, $iStartY + $iLineHeight * 2, $iW, $iLineHeight)
        _GDIPlus_GraphicsDrawStringEx($g_hBackBuffer, $sNative, $hFontTiny, $tLayout, $hFormat, $hBrushDim)
    EndIf

    _GDIPlus_FontDispose($hFontSmall)
    _GDIPlus_FontDispose($hFontTiny)
    _GDIPlus_BrushDispose($hBrush)
    _GDIPlus_BrushDispose($hBrushDim)
    _GDIPlus_StringFormatDispose($hFormat)
EndFunc

; Zeichnet detaillierte Monitor-Auflösung mit physischen Daten - verbesserte Lesbarkeit
Func _DrawMonitorResolutionDetailed($iMonitor, $iX, $iY, $iW, $iH, $iPhysicalWidth, $iPhysicalHeight, $fScaling)
    Local $hFamily = _GetFontFamily()

    ; Kleinere Schriftgrößen um Abschneidung zu vermeiden
    Local $hFontMedium = _GDIPlus_FontCreate($hFamily, 9, 1)  ; Bold für Haupttext
    Local $hFontSmall = _GDIPlus_FontCreate($hFamily, 8, 0)   ; Normal für Details

    ; Bessere Farben mit Schatten für bessere Lesbarkeit
    Local $hBrushShadow = _GDIPlus_BrushCreateSolid(0x80000000)    ; Schatten
    Local $hBrushMain = _GDIPlus_BrushCreateSolid(0xFFFFFFFF)      ; Haupttext weiß
    Local $hBrushDetail = _GDIPlus_BrushCreateSolid(0xFFE0E0E0)    ; Detailtext heller

    Local $hFormat = _GDIPlus_StringFormatCreate()
    _GDIPlus_StringFormatSetAlign($hFormat, 1) ; Center

    ; Effektive Auflösung (das was Windows sieht)
    Local $sEffective = $g_aMonitors[$iMonitor][0] & " × " & $g_aMonitors[$iMonitor][1]

    ; Skalierungsinfo
    Local $sScaling = Int($fScaling * 100) & "% Skalierung"

    ; Native/Physische Auflösung
    Local $sNative = ""
    If $fScaling > 1.0 Then
        $sNative = "Nativ: " & $iPhysicalWidth & " × " & $iPhysicalHeight
    Else
        $sScaling = "100% (keine Skalierung)"
    EndIf

    ; Zeichne die Informationen untereinander mit Schatten für bessere Lesbarkeit
    Local $iLineHeight = 12  ; Kompaktere Zeilenhöhe
    Local $iStartY = $iY + $iH - 40  ; Weniger Platz unten

    ; Zeile 1: Effektive Auflösung (prominenter) mit Schatten
    Local $tLayoutShadow = _GDIPlus_RectFCreate($iX + 1, $iStartY + 1, $iW, $iLineHeight)
    Local $tLayout = _GDIPlus_RectFCreate($iX, $iStartY, $iW, $iLineHeight)
    _GDIPlus_GraphicsDrawStringEx($g_hBackBuffer, $sEffective, $hFontMedium, $tLayoutShadow, $hFormat, $hBrushShadow)
    _GDIPlus_GraphicsDrawStringEx($g_hBackBuffer, $sEffective, $hFontMedium, $tLayout, $hFormat, $hBrushMain)

    ; Zeile 2: Skalierung mit Schatten
    $tLayoutShadow = _GDIPlus_RectFCreate($iX + 1, $iStartY + $iLineHeight + 1, $iW, $iLineHeight)
    $tLayout = _GDIPlus_RectFCreate($iX, $iStartY + $iLineHeight, $iW, $iLineHeight)
    _GDIPlus_GraphicsDrawStringEx($g_hBackBuffer, $sScaling, $hFontSmall, $tLayoutShadow, $hFormat, $hBrushShadow)
    _GDIPlus_GraphicsDrawStringEx($g_hBackBuffer, $sScaling, $hFontSmall, $tLayout, $hFormat, $hBrushDetail)

    ; Zeile 3: Native Auflösung (wenn skaliert) mit Schatten
    If $sNative <> "" Then
        $tLayoutShadow = _GDIPlus_RectFCreate($iX + 1, $iStartY + $iLineHeight * 2 + 1, $iW, $iLineHeight)
        $tLayout = _GDIPlus_RectFCreate($iX, $iStartY + $iLineHeight * 2, $iW, $iLineHeight)
        _GDIPlus_GraphicsDrawStringEx($g_hBackBuffer, $sNative, $hFontSmall, $tLayoutShadow, $hFormat, $hBrushShadow)
        _GDIPlus_GraphicsDrawStringEx($g_hBackBuffer, $sNative, $hFontSmall, $tLayout, $hFormat, $hBrushDetail)
    EndIf

    ; Cleanup
    _GDIPlus_FontDispose($hFontMedium)
    _GDIPlus_FontDispose($hFontSmall)
    _GDIPlus_BrushDispose($hBrushShadow)
    _GDIPlus_BrushDispose($hBrushMain)
    _GDIPlus_BrushDispose($hBrushDetail)
    _GDIPlus_StringFormatDispose($hFormat)
EndFunc

; Zeichnet das GUI-Fenster
Func _DrawGUIWindow()
    If Not IsHWnd($g_hMainGUI) Then Return

    Local $aPos = WinGetPos($g_hMainGUI)
    If Not IsArray($aPos) Then Return

    ; Gleiche Geometrie wie beim Zeichnen der Monitore verwenden
    Local $aRects = 0
    If Not _BuildVisualLayout($aRects) Then Return

    ; Monitor bestimmen, auf dem die GUI aktuell liegt
    Local $iMonitor = _GetMonitorAtPoint($aPos[0] + $aPos[2] / 2, $aPos[1] + $aPos[3] / 2)
    If $iMonitor < 1 Or $iMonitor > $aRects[0][0] Then $iMonitor = $g_iCurrentScreenNumber
    If $iMonitor < 1 Or $iMonitor > $aRects[0][0] Then Return

    Local $iMonWidth = $g_aMonitors[$iMonitor][0]
    Local $iMonHeight = $g_aMonitors[$iMonitor][1]
    If $iMonWidth <= 0 Or $iMonHeight <= 0 Then Return

    ; Reale GUI-Position relativ zum Monitor auf das Visualizer-Rechteck abbilden
    Local $fRelX = ($aPos[0] - $g_aMonitors[$iMonitor][2]) / $iMonWidth
    Local $fRelY = ($aPos[1] - $g_aMonitors[$iMonitor][3]) / $iMonHeight

    Local $iRectX = $aRects[$iMonitor][0]
    Local $iRectY = $aRects[$iMonitor][1]
    Local $iRectW = $aRects[$iMonitor][2]
    Local $iRectH = $aRects[$iMonitor][3]

    Local $iX = $iRectX + ($fRelX * $iRectW)
    Local $iY = $iRectY + ($fRelY * $iRectH)
    Local $iW = ($aPos[2] / $iMonWidth) * $iRectW
    Local $iH = ($aPos[3] / $iMonHeight) * $iRectH

    ; Bestimme Farbe basierend auf Status
    Local $iColor = 0x8000FF00  ; Standard: Semi-transparent grün
    Local $iBorderColor = 0xFF00AA00  ; Dunkelgrün

    ; Wenn GUI ausgefahren ist, zeichne sie AUSSERHALB des Monitors
    If $g_bWindowIsOut Then
        $iColor = 0x80FFA500  ; Semi-transparent orange (ausgefahren)
        $iBorderColor = 0xFFFF6600  ; Orange Rand

        ; mit nur 8 Pixel sichtbar (skaliert)
        Local $iVisiblePixels = $g_iVisibleEdgePixels * $g_fScale
        If $iVisiblePixels < 1 Then $iVisiblePixels = 1

        ; Korrigiere die GUI-Position basierend auf Slide-Richtung
        Switch $g_sWindowIsAt
            Case $POS_LEFT, "Left"
                ; GUI ist links vom Monitor - nur sichtbarer Rand am linken Monitor-Rand
                $iX = $iRectX - $iW + $iVisiblePixels

            Case $POS_RIGHT, "Right"
                ; GUI ist rechts vom Monitor - nur sichtbarer Rand am rechten Monitor-Rand
                $iX = $iRectX + $iRectW - $iVisiblePixels

            Case $POS_TOP, "Top"
                ; GUI ist oberhalb vom Monitor - nur sichtbarer Rand am unteren Monitor-Rand
                $iY = $iRectY - $iH + $iVisiblePixels

            Case $POS_BOTTOM, "Bottom"
                ; GUI ist unterhalb vom Monitor - nur sichtbarer Rand am oberen Monitor-Rand
                $iY = $iRectY + $iRectH - $iVisiblePixels
        EndSwitch

        ; Zeichne den sichtbaren Teil auf dem Monitor hervorgehoben
        Local $hPenVisible = _GDIPlus_PenCreate(0xFFFFFF00, 2)  ; Gelber Rand für sichtbaren Teil
        Local $hBrushVisible = _GDIPlus_BrushCreateSolid(0x40FFFF00)  ; Semi-transparent gelb

        Local $iEdgeH = _Min($iH, $iRectH)
        Local $iEdgeW = _Min($iW, $iRectW)

        Switch $g_sWindowIsAt
            Case $POS_LEFT, "Left"
                _GDIPlus_GraphicsFillRect($g_hBackBuffer, $iRectX, $iY, $iVisiblePixels, $iEdgeH, $hBrushVisible)
                _GDIPlus_GraphicsDrawRect($g_hBackBuffer, $iRectX, $iY, $iVisiblePixels, $iEdgeH, $hPenVisible)

            Case $POS_RIGHT, "Right"
                _GDIPlus_GraphicsFillRect($g_hBackBuffer, $iRectX + $iRectW - $iVisiblePixels, $iY, $iVisiblePixels, $iEdgeH, $hBrushVisible)
                _GDIPlus_GraphicsDrawRect($g_hBackBuffer, $iRectX + $iRectW - $iVisiblePixels, $iY, $iVisiblePixels, $iEdgeH, $hPenVisible)

            Case $POS_TOP, "Top"
                _GDIPlus_GraphicsFillRect($g_hBackBuffer, $iX, $iRectY, $iEdgeW, $iVisiblePixels, $hBrushVisible)
                _GDIPlus_GraphicsDrawRect($g_hBackBuffer, $iX, $iRectY, $iEdgeW, $iVisiblePixels, $hPenVisible)

            Case $POS_BOTTOM, "Bottom"
                _GDIPlus_GraphicsFillRect($g_hBackBuffer, $iX, $iRectY + $iRectH - $iVisiblePixels, $iEdgeW, $iVisiblePixels, $hBrushVisible)
                _GDIPlus_GraphicsDrawRect($g_hBackBuffer, $iX, $iRectY + $iRectH - $iVisiblePixels, $iEdgeW, $iVisiblePixels, $hPenVisible)
        EndSwitch

        _GDIPlus_PenDispose($hPenVisible)
        _GDIPlus_BrushDispose($hBrushVisible)
    EndIf

    ; Zeichne GUI als Rechteck
    Local $hBrush = _GDIPlus_BrushCreateSolid($iColor)
    _GDIPlus_GraphicsFillRect($g_hBackBuffer, $iX, $iY, $iW, $iH, $hBrush)

    Local $hPen = _GDIPlus_PenCreate($iBorderColor, 2)
    _GDIPlus_GraphicsDrawRect($g_hBackBuffer, $iX, $iY, $iW, $iH, $hPen)

    ; Zeichne Status-Text in der GUI
    Local $hFont = _GDIPlus_FontCreate(_GetFontFamily(), 8, 1)
    Local $hBrushText = _GDIPlus_BrushCreateSolid(0xFFFFFFFF)
    Local $hFormat = _GDIPlus_StringFormatCreate()
    _GDIPlus_StringFormatSetAlign($hFormat, 1)
    _GDIPlus_StringFormatSetLineAlign($hFormat, 1)

    Local $sStatusText = "GUI"
    If $g_bWindowIsOut Then
        $sStatusText = "OUT: " & $g_sWindowIsAt
    EndIf

    Local $tLayout = _GDIPlus_RectFCreate($iX, $iY, $iW, $iH)
    _GDIPlus_GraphicsDrawStringEx($g_hBackBuffer, $sStatusText, $hFont, $tLayout, $hFormat, $hBrushText)

    _GDIPlus_FontDispose($hFont)
    _GDIPlus_BrushDispose($hBrushText)
    _GDIPlus_StringFormatDispose($hFormat)
    _GDIPlus_BrushDispose($hBrush)
    _GDIPlus_PenDispose($hPen)
EndFunc

; Zeichnet den Info-Button
Func _DrawInfoButton()
    Local $iButtonX = $g_iVisWidth - 140
    Local $iButtonY = $g_iVisHeight - 45
    Local $iButtonW = 100
    Local $iButtonH = 30

    ; Button-Hintergrund
    _DrawRoundedRectangle($iButtonX, $iButtonY, $iButtonW, $iButtonH, 4, 0xFFE5E5E5, 0xFFCCCCCC)

    ; Button-Text
    Local $hFont = _GDIPlus_FontCreate(_GetFontFamily(), 10, 0)
    Local $hBrush = _GDIPlus_BrushCreateSolid(0xFF000000)
    Local $hFormat = _GDIPlus_StringFormatCreate()
    _GDIPlus_StringFormatSetAlign($hFormat, 1)
    _GDIPlus_StringFormatSetLineAlign($hFormat, 1)

    Local $tLayout = _GDIPlus_RectFCreate($iButtonX, $iButtonY, $iButtonW, $iButtonH)
    _GDIPlus_GraphicsDrawStringEx($g_hBackBuffer, "ℹ Info", $hFont, $tLayout, $hFormat, $hBrush)

    _GDIPlus_FontDispose($hFont)
    _GDIPlus_BrushDispose($hBrush)
    _GDIPlus_StringFormatDispose($hFormat)
EndFunc
