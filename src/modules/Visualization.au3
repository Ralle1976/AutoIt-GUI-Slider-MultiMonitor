#include-once
#include <GDIPlus.au3>
#include <WindowsConstants.au3>
#include <GUIConstantsEx.au3>
#include <Math.au3>
#include <WinAPISysWin.au3>
#include "..\includes\GlobalVars.au3"
#include "..\includes\Constants.au3"
#include "MonitorDetection.au3"
#include "Logging.au3"
#include "WindowPlacement.au3"
#include "VisualizationLayout.au3"
#include "VisualizationDraw.au3"
#include "VisualizationFrame.au3"

; ==========================================
; Windows 11 Style Monitor Visualisierung - Steuerung
; ==========================================
; Lebenszyklus (Init/Update/Close), Fensternachrichten und Info-Anzeige.
; Die Geometrie liegt in VisualizationLayout.au3, das Zeichnen in
; VisualizationDraw.au3 - beide rechnen in den Einheiten des Layouts
; (600x400). Fenster, Bild und Schriften tragen die Anzeigeskalierung des
; Monitors: $g_fVisFactor streckt das Bild, die Welt-Transformation streckt
; die Formen mit; Texte zeichnet VisualizationDraw.au3 in Pixeln ohne sie.
; Ein Update zeichnet nur, wenn sich der Frame geändert hat: sein Schlüssel
; steht in VisualizationFrame.au3.

Global $g_bGDIPlusStarted = False

; Die Anzeigeskalierung des primären Monitors, auf dem das Fenster steht.
; 1, wenn Windows sie nicht sagt; nie kleiner als 1, Text soll nicht schrumpfen.
Func _GetVisualizerFactor()
    Local $iDpi = _GetMonitorDpi(_GetPrimaryMonitor())
    If $iDpi <= 0 Then Return 1.0

    Local $fFactor = $iDpi / $DPI_DEFAULT
    If $fFactor < 1.0 Then $fFactor = 1.0
    If $fFactor > 5.0 Then $fFactor = 5.0
    Return $fFactor
EndFunc

; Einheiten des Layouts in Pixel des Fensters, gerundet
Func _VisPixels($iUnits)
    Return Int($iUnits * $g_fVisFactor + 0.5)
EndFunc

; Pixel des Fensters in Einheiten des Layouts, abgerundet: Jeder Pixel liegt
; ganz in dem Rechteck, auf das er zeigt
Func _VisUnits($iPixels)
    Return Int($iPixels / $g_fVisFactor)
EndFunc

; Initialisiert die Windows 11 Style Visualisierung
Func _InitVisualization()
    _LogInfo("Initialisiere Windows 11 Style Monitor-Visualisierung...")

    ; Bereits initialisiert -> nichts tun (verhindert GDI+-Refcount-Leck)
    If IsHWnd($g_hVisualizerGUI) Then Return True

    ; GDI+ initialisieren (nur einmal)
    If Not $g_bGDIPlusStarted Then
        _GDIPlus_Startup()
        $g_bGDIPlusStarted = True
    EndIf

    ; Fenster und Bild in der Anzeigeskalierung: bei 200 % 1200x800 Pixel
    If $g_fVisFactor <= 0 Then $g_fVisFactor = _GetVisualizerFactor()
    Local $iWindowWidth = _VisPixels($g_iVisWidth)
    Local $iWindowHeight = _VisPixels($g_iVisHeight)

    ; Visualisierungs-GUI erstellen
    $g_hVisualizerGUI = GUICreate("Anzeigeeinstellungen - GUI Slider", $iWindowWidth, $iWindowHeight, -1, -1, _
                                  BitOR($WS_POPUP, $WS_BORDER), BitOR($WS_EX_TOOLWINDOW, $WS_EX_TOPMOST))

    If Not IsHWnd($g_hVisualizerGUI) Then
        _LogError("Konnte Visualisierungs-GUI nicht erstellen")
        Return False
    EndIf

    ; GDI+ Objekte erstellen
    $g_hGraphics = _GDIPlus_GraphicsCreateFromHWND($g_hVisualizerGUI)
    $g_hBitmap = _GDIPlus_BitmapCreateFromGraphics($iWindowWidth, $iWindowHeight, $g_hGraphics)
    $g_hBackBuffer = _GDIPlus_ImageGetGraphicsContext($g_hBitmap)
    $g_hPresentBitmap = _GDIPlus_BitmapCreateFromGraphics($iWindowWidth, $iWindowHeight, $g_hGraphics)
    $g_hPresentGraphics = _GDIPlus_ImageGetGraphicsContext($g_hPresentBitmap)
    $g_hVisScaleMatrix = _GDIPlus_MatrixCreate()
    $g_hVisIdentityMatrix = _GDIPlus_MatrixCreate()

    If $g_hGraphics = 0 Or $g_hBitmap = 0 Or $g_hBackBuffer = 0 Or $g_hPresentBitmap = 0 Or _
       $g_hPresentGraphics = 0 Or $g_hVisScaleMatrix = 0 Or $g_hVisIdentityMatrix = 0 Then
        _LogError("Konnte GDI+-Objekte nicht erstellen")
        _CloseVisualization()
        Return False
    EndIf

    ; Anti-Aliasing aktivieren
    _GDIPlus_GraphicsSetSmoothingMode($g_hBackBuffer, 4) ; SmoothingModeAntiAlias8x8
    _GDIPlus_GraphicsSetTextRenderingHint($g_hBackBuffer, 5) ; TextRenderingHintAntiAliasGridFit

    ; Die Formen zeichnet die streckende Transformation, Texte die Identität
    ; in Pixeln (_DrawVisualizerText in VisualizationDraw.au3)
    _GDIPlus_MatrixScale($g_hVisScaleMatrix, $g_fVisFactor, $g_fVisFactor)
    _GDIPlus_GraphicsSetTransform($g_hBackBuffer, $g_hVisScaleMatrix)

    ; Skalierung berechnen
    _CalculateScale()

    ; GUI positionieren (rechts unten)
    Local $iX = @DesktopWidth - $iWindowWidth - 20
    Local $iY = @DesktopHeight - $iWindowHeight - 60
    WinMove($g_hVisualizerGUI, "", $iX, $iY)

    ; Message-Handler registrieren
    GUIRegisterMsg($WM_LBUTTONDOWN, "_OnVisualizerClick")
    GUIRegisterMsg($WM_MOUSEMOVE, "_OnVisualizerMouseMove")
    GUIRegisterMsg($WM_MOUSELEAVE, "_OnVisualizerMouseLeave")
    GUIRegisterMsg($WM_ERASEBKGND, "_OnVisualizerEraseBkgnd")

    ; GUI anzeigen
    GUISetState(@SW_SHOW, $g_hVisualizerGUI)

    ; WICHTIG: Sofort die erste Visualisierung zeichnen
    _UpdateVisualization()

    _LogInfo("Windows 11 Style Monitor-Visualisierung initialisiert und gezeichnet: " & _
             $iWindowWidth & "x" & $iWindowHeight & " Pixel, Faktor " & $g_fVisFactor)
    Return True
EndFunc

; Aktualisiert die Windows 11 Visualisierung
Func _UpdateVisualization()
    If Not IsHWnd($g_hVisualizerGUI) Then Return
    If Not IsArray($g_aMonitors) Then Return
    If $g_aMonitors[0][0] = 0 Then Return

    ; Die Monitor-Geometrie pflegt MonitorChange.au3 - der Visualizer
    ; zeichnet sie nur. Eine eigene Neuerkennung hier wuerde den internen
    ; Zustand halb aktualisieren (Geometrie ja, physisches Mapping nein)
    ; und das Log spammen.

    ; Aktualisiere aktuellen Monitor basierend auf GUI-Position
    If IsHWnd($g_hMainGUI) Then
        Local $aPos = WinGetPos($g_hMainGUI)
        If IsArray($aPos) Then
            Local $iDetectedMonitor = _GetMonitorAtPoint($aPos[0] + $aPos[2]/2, $aPos[1] + $aPos[3]/2)
            If $iDetectedMonitor > 0 And $iDetectedMonitor <> $g_iCurrentScreenNumber Then
                _LogDebug("Monitor-Wechsel erkannt: " & $g_iCurrentScreenNumber & " -> " & $iDetectedMonitor)
                $g_iCurrentScreenNumber = $iDetectedMonitor
            EndIf
        EndIf
    EndIf

    ; Gezeichnet wird nur, wenn sich etwas im Bild geändert hat. Die Schleife
    ; fragt zehnmal in der Sekunde, und jeder ihrer Frames kostete in Ruhe
    ; 5 bis 7 % eines Kerns. Der Schlüssel nennt alles, wovon das Bild
    ; abhängt (VisualizationFrame.au3). Er wird vor dem Zeichnen genommen und
    ; danach gemerkt: Er beschreibt nie einen Zustand, den das Bild nicht
    ; zeigt. Was sich danach ändert, zeichnet der nächste Aufruf.
    Local $sFrame = _VisualFrameKey()
    If $sFrame = $g_sVisualFrameDrawn Then Return
    _DrawVisualization()
    $g_sVisualFrameDrawn = $sFrame
EndFunc

; Schließt die Visualisierung
Func _CloseVisualization()
    _LogInfo("Schließe Windows 11 Monitor-Visualisierung...")

    If IsHWnd($g_hVisualizerGUI) Then
        GUIDelete($g_hVisualizerGUI)
    EndIf
    $g_hVisualizerGUI = 0

    ; GDI+ Objekte freigeben (Handles nullen, damit kein Doppel-Dispose möglich ist)
    If $g_hBackBuffer <> 0 Then _GDIPlus_GraphicsDispose($g_hBackBuffer)
    $g_hBackBuffer = 0
    If $g_hPresentGraphics <> 0 Then _GDIPlus_GraphicsDispose($g_hPresentGraphics)
    $g_hPresentGraphics = 0
    If $g_hBitmap <> 0 Then _GDIPlus_BitmapDispose($g_hBitmap)
    $g_hBitmap = 0
    If $g_hPresentBitmap <> 0 Then _GDIPlus_BitmapDispose($g_hPresentBitmap)
    $g_hPresentBitmap = 0
    If $g_hGraphics <> 0 Then _GDIPlus_GraphicsDispose($g_hGraphics)
    $g_hGraphics = 0
    If $g_hVisScaleMatrix <> 0 Then _GDIPlus_MatrixDispose($g_hVisScaleMatrix)
    $g_hVisScaleMatrix = 0
    If $g_hVisIdentityMatrix <> 0 Then _GDIPlus_MatrixDispose($g_hVisIdentityMatrix)
    $g_hVisIdentityMatrix = 0

    ; Gecachte Font-Familie freigeben
    _ReleaseFontFamily()

    ; GDI+ nur herunterfahren, wenn es auch gestartet wurde
    If $g_bGDIPlusStarted Then
        _GDIPlus_Shutdown()
        $g_bGDIPlusStarted = False
    EndIf

    ; Der nächste Start misst die Anzeigeskalierung neu und hat noch kein
    ; gezeichnetes Bild
    $g_fVisFactor = 0
    $g_sVisualFrameDrawn = ""
EndFunc

; Click-Handler für Visualizer
Func _OnVisualizerClick($hWnd, $iMsg, $wParam, $lParam)
    If $hWnd <> $g_hVisualizerGUI Then Return $GUI_RUNDEFMSG

    Local $iX = BitAND($lParam, 0xFFFF)
    Local $iY = BitAND(BitShift($lParam, 16), 0xFFFF)

    ; Die Nachricht zählt in Pixeln des Fensters, das Layout in seinen Einheiten
    $iX = _VisUnits($iX)
    $iY = _VisUnits($iY)

    ; Prüfe ob Info-Button geklickt wurde
    Local $aInfo = _GetInfoButtonRect()
    If $iX >= $aInfo[0] And $iX <= $aInfo[0] + $aInfo[2] And _
       $iY >= $aInfo[1] And $iY <= $aInfo[1] + $aInfo[3] Then
        _ShowVisualizerInfo()
        Return 0
    EndIf

    ; Ein Klick auf einen anderen Monitor wechselt dorthin: Das Fenster kommt
    ; in seine Mitte. Nur die Nummer zu setzen reichte nie - das Update liest
    ; den Monitor des Fensters zurück und machte die Wahl sofort rückgängig.
    ; Während eine Animation läuft, gehört das Fenster ihr.
    Local $iClickedMonitor = _GetMonitorAtVisualizerPoint($iX, $iY)
    If $iClickedMonitor > 0 And $iClickedMonitor <> $g_iCurrentScreenNumber Then
        If Not $g_bIsAnimating Then _CenterOnMonitor($g_hMainGUI, $iClickedMonitor)
        _UpdateVisualization()
    EndIf

    Return 0
EndFunc

; MouseMove-Handler für Hover-Effekte
Func _OnVisualizerMouseMove($hWnd, $iMsg, $wParam, $lParam)
    If $hWnd <> $g_hVisualizerGUI Then Return $GUI_RUNDEFMSG

    Local $iX = BitAND($lParam, 0xFFFF)
    Local $iY = BitAND(BitShift($lParam, 16), 0xFFFF)

    ; Die Nachricht zählt in Pixeln des Fensters, das Layout in seinen Einheiten
    $iX = _VisUnits($iX)
    $iY = _VisUnits($iY)

    ; Welcher Monitor wird gehovert?
    Local $iHoverMonitor = _GetMonitorAtVisualizerPoint($iX, $iY)

    If $iHoverMonitor <> $g_iLastHoveredMonitor Then
        $g_iHoveredMonitor = $iHoverMonitor
        $g_iLastHoveredMonitor = $iHoverMonitor

        ; Alle Informationen sind bereits auf den Monitoren sichtbar
        _UpdateVisualization()
    EndIf

    Return 0
EndFunc

; MouseLeave-Handler
Func _OnVisualizerMouseLeave($hWnd, $iMsg, $wParam, $lParam)
    If $hWnd <> $g_hVisualizerGUI Then Return $GUI_RUNDEFMSG

    $g_iHoveredMonitor = 0
    $g_iLastHoveredMonitor = 0
    ToolTip("")
    _UpdateVisualization()

    Return $GUI_RUNDEFMSG
EndFunc

; Neuzeichnen des Hintergrundes, sobald Windows das Fenster neu zeichnen
; lässt, ohne auf den nächsten Zug der Hauptschleife zu warten. Das Fenster
; hat keinen eigenen Zustand - was es zeigt, ist das letzte fertige Bild -
; und das kommt hier in den DC der Nachricht; 1 sagt: der Grund ist erledigt.
; Nicht der Backbuffer: Die Nachricht kommt auch mitten in einem Frame an.
; Im Bild der kompilierten App aus einem Gate standen dann Titel und
; Monitore mit ihren Nummern, aber kein Marker, keine Legende und kein
; Info-Button.
Func _OnVisualizerEraseBkgnd($hWnd, $iMsg, $wParam, $lParam)
    If $hWnd <> $g_hVisualizerGUI Or $g_hPresentBitmap = 0 Then Return $GUI_RUNDEFMSG

    Local $hGraphic = _GDIPlus_GraphicsCreateFromHDC($wParam)
    If $hGraphic = 0 Then Return $GUI_RUNDEFMSG
    _GDIPlus_GraphicsDrawImage($hGraphic, $g_hPresentBitmap, 0, 0)
    _GDIPlus_GraphicsDispose($hGraphic)
    Return 1
EndFunc

; Zeigt große Nummern auf den echten Monitoren
Func _IdentifyMonitors()
    _LogInfo("Zeige Monitor-Identifikation...")

    If Not IsArray($g_aMonitors) Then Return
    If $g_aMonitors[0][0] = 0 Then Return

    Local $aIdentifyGUIs[$g_aMonitors[0][0] + 1]

    For $i = 1 To $g_aMonitors[0][0]
        ; Erstelle transparentes Fenster für jeden Monitor
        Local $hIdentifyGUI = GUICreate("", 250, 250, _
                                       $g_aMonitors[$i][2] + ($g_aMonitors[$i][0] - 250) / 2, _
                                       $g_aMonitors[$i][3] + ($g_aMonitors[$i][1] - 250) / 2, _
                                       $WS_POPUP, BitOR($WS_EX_LAYERED, $WS_EX_TRANSPARENT, $WS_EX_TOPMOST, $WS_EX_TOOLWINDOW))

        If Not IsHWnd($hIdentifyGUI) Then ContinueLoop

        ; Setze Transparenz
        _WinAPI_SetLayeredWindowAttributes($hIdentifyGUI, 0x000000, 0, $LWA_COLORKEY)
        GUISetBkColor(0x000000, $hIdentifyGUI)

        ; Erstelle Graphics-Objekt
        Local $hGraphic = _GDIPlus_GraphicsCreateFromHWND($hIdentifyGUI)
        _GDIPlus_GraphicsSetSmoothingMode($hGraphic, 4)

        ; Zeichne weißen Kreis mit Schatten
        Local $hBrushShadow = _GDIPlus_BrushCreateSolid(0x80000000)
        _GDIPlus_GraphicsFillEllipse($hGraphic, 27, 27, 200, 200, $hBrushShadow)

        Local $hBrushBg = _GDIPlus_BrushCreateSolid(0xFFFFFFFF)
        _GDIPlus_GraphicsFillEllipse($hGraphic, 25, 25, 200, 200, $hBrushBg)

        ; Zeichne Monitor-Nummer
        Local $hFont = _CreateVisualizerFont(100, 0)
        Local $hBrush = _GDIPlus_BrushCreateSolid(0xFF000000)
        Local $hFormat = _GDIPlus_StringFormatCreate()
        _GDIPlus_StringFormatSetAlign($hFormat, 1)
        _GDIPlus_StringFormatSetLineAlign($hFormat, 1)

        Local $tLayout = _GDIPlus_RectFCreate(25, 25, 200, 200)
        _GDIPlus_GraphicsDrawStringEx($hGraphic, String($i), $hFont, $tLayout, $hFormat, $hBrush)

        GUISetState(@SW_SHOWNOACTIVATE, $hIdentifyGUI)
        $aIdentifyGUIs[$i] = $hIdentifyGUI

        ; Cleanup
        _GDIPlus_GraphicsDispose($hGraphic)
        _GDIPlus_BrushDispose($hBrushShadow)
        _GDIPlus_BrushDispose($hBrushBg)
        _GDIPlus_BrushDispose($hBrush)
        _GDIPlus_FontDispose($hFont)
        _GDIPlus_StringFormatDispose($hFormat)
    Next

    ; Zeige für 2 Sekunden
    Sleep(2000)

    ; Schließe alle Identifikations-Fenster
    For $i = 1 To $g_aMonitors[0][0]
        If IsHWnd($aIdentifyGUIs[$i]) Then GUIDelete($aIdentifyGUIs[$i])
    Next

    _LogInfo("Monitor-Identifikation beendet")
EndFunc

; Zeigt System-Informationen im Visualizer an
Func _ShowVisualizerInfo()
    ; Die Daten, mit denen der Slider arbeitet - die Karte zeigt dieselben
    Local $aMonitors = $g_aMonitors
    If Not _IsUsableMonitorArray($aMonitors) Then
        MsgBox(48, "Monitor-Visualizer Info", "Keine Monitor-Daten verfügbar.")
        Return
    EndIf

    Local $sInfo = "=== MONITOR-SYSTEM INFORMATIONEN ===" & @CRLF & @CRLF

    $sInfo &= "Anzahl Monitore: " & $aMonitors[0][0] & @CRLF
    $sInfo &= "Aktueller Monitor: " & $g_iCurrentScreenNumber & @CRLF
    $sInfo &= "GUI Status: " & ($g_bWindowIsOut ? "Ausgefahren (" & $g_sWindowIsAt & ")" : "Eingefahren") & @CRLF
    $sInfo &= "Slider Modus: " & (_GetCurrentSliderMode()) & @CRLF & @CRLF

    $sInfo &= "MONITOR DETAILS:" & @CRLF
    $sInfo &= "─────────────────────────────" & @CRLF

    For $i = 1 To $aMonitors[0][0]
        $sInfo &= "Monitor " & $i & ": " & $aMonitors[$i][0] & "x" & $aMonitors[$i][1]
        $sInfo &= " @ Position " & $aMonitors[$i][2] & "," & $aMonitors[$i][3]
        If $i = $g_iCurrentScreenNumber Then $sInfo &= " (AKTUELL)"
        $sInfo &= @CRLF
    Next

    $sInfo &= @CRLF & "VISUALIZER STEUERUNG:" & @CRLF
    $sInfo &= "─────────────────────────────" & @CRLF
    $sInfo &= "• Klick auf Monitor: Zu diesem Monitor wechseln" & @CRLF
    $sInfo &= "• Grüner Rahmen: Das Slider-Fenster liegt im Monitor" & @CRLF
    $sInfo &= "• Oranger Rahmen: Fenster ausgefahren, an der Kante, an der es parkt" & @CRLF
    $sInfo &= "• Gelber Streifen: Der Rand, der dabei sichtbar bleibt (" & $g_iVisibleEdgePixels & " Pixel)" & @CRLF
    $sInfo &= "• Fett in der Legende: Der aktuelle Monitor" & @CRLF

    MsgBox(64, "Monitor-Visualizer Info", $sInfo)
EndFunc

; Hilfsfunktion um aktuellen Slider-Modus zu ermitteln
Func _GetCurrentSliderMode()
    If $g_bContinuousSlideMode Then
        Return "Continuous (Empfohlen)"
    ElseIf $g_bClassicSliderMode Then
        Return "Classic (2-Klick)"
    ElseIf $g_bDirectSlideMode Then
        Return "Direct"
    Else
        Return "Standard"
    EndIf
EndFunc
