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
#include "VisualizationLayout.au3"
#include "VisualizationDraw.au3"

; ==========================================
; Windows 11 Style Monitor Visualisierung - Steuerung
; ==========================================
; Lebenszyklus (Init/Update/Close), Fensternachrichten und Info-Anzeige.
; Die Geometrie liegt in VisualizationLayout.au3, das Zeichnen in
; VisualizationDraw.au3.

Global $g_bGDIPlusStarted = False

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

    ; Visualisierungs-GUI erstellen
    $g_hVisualizerGUI = GUICreate("Anzeigeeinstellungen - GUI Slider", $g_iVisWidth, $g_iVisHeight, -1, -1, _
                                  BitOR($WS_POPUP, $WS_BORDER), BitOR($WS_EX_TOOLWINDOW, $WS_EX_TOPMOST))

    If Not IsHWnd($g_hVisualizerGUI) Then
        _LogError("Konnte Visualisierungs-GUI nicht erstellen")
        Return False
    EndIf

    ; GDI+ Objekte erstellen
    $g_hGraphics = _GDIPlus_GraphicsCreateFromHWND($g_hVisualizerGUI)
    $g_hBitmap = _GDIPlus_BitmapCreateFromGraphics($g_iVisWidth, $g_iVisHeight, $g_hGraphics)
    $g_hBackBuffer = _GDIPlus_ImageGetGraphicsContext($g_hBitmap)

    If $g_hGraphics = 0 Or $g_hBitmap = 0 Or $g_hBackBuffer = 0 Then
        _LogError("Konnte GDI+-Objekte nicht erstellen")
        _CloseVisualization()
        Return False
    EndIf

    ; Anti-Aliasing aktivieren
    _GDIPlus_GraphicsSetSmoothingMode($g_hBackBuffer, 4) ; SmoothingModeAntiAlias8x8
    _GDIPlus_GraphicsSetTextRenderingHint($g_hBackBuffer, 5) ; TextRenderingHintAntiAliasGridFit

    ; Skalierung berechnen
    _CalculateScale()

    ; GUI positionieren (rechts unten)
    Local $iX = @DesktopWidth - $g_iVisWidth - 20
    Local $iY = @DesktopHeight - $g_iVisHeight - 60
    WinMove($g_hVisualizerGUI, "", $iX, $iY)

    ; Message-Handler registrieren
    GUIRegisterMsg($WM_LBUTTONDOWN, "_OnVisualizerClick")
    GUIRegisterMsg($WM_MOUSEMOVE, "_OnVisualizerMouseMove")
    GUIRegisterMsg($WM_MOUSELEAVE, "_OnVisualizerMouseLeave")

    ; GUI anzeigen
    GUISetState(@SW_SHOW, $g_hVisualizerGUI)

    ; WICHTIG: Sofort die erste Visualisierung zeichnen
    _UpdateVisualization()

    _LogInfo("Windows 11 Style Monitor-Visualisierung initialisiert und gezeichnet")
    Return True
EndFunc

; Aktualisiert die Windows 11 Visualisierung
Func _UpdateVisualization()
    If Not IsHWnd($g_hVisualizerGUI) Then Return
    If Not IsArray($g_aMonitors) Then Return
    If $g_aMonitors[0][0] = 0 Then Return

    ; Die Monitor-Erkennung ist teuer (EnumDisplayDevices + alle Display-Modi).
    ; Sie wird deshalb nur alle 2 Sekunden erneut ausgeführt, nicht pro Frame.
    Static $iLastMonitorCheck = 0
    Static $iLastMonitorCount = -1
    Static $sLastMonitorConfig = ""

    If $iLastMonitorCount < 0 Or TimerDiff($iLastMonitorCheck) > 2000 Then
        $iLastMonitorCheck = TimerInit()

        ; Hole aktuelle Monitor-Konfiguration
        Local $aCurrentMonitors = _GetMonitors()
        Local $iCurrentCount = 0
        If IsArray($aCurrentMonitors) Then $iCurrentCount = $aCurrentMonitors[0][0]

        If $iCurrentCount > 0 Then
            Local $sCurrentConfig = ""
            For $i = 1 To $iCurrentCount
                $sCurrentConfig &= $aCurrentMonitors[$i][0] & "x" & $aCurrentMonitors[$i][1] & "@" & $aCurrentMonitors[$i][2] & "," & $aCurrentMonitors[$i][3] & "|"
            Next

            ; Prüfe auf Änderungen
            If $iCurrentCount <> $iLastMonitorCount Or $sCurrentConfig <> $sLastMonitorConfig Then
                _LogInfo("Monitor-Konfiguration geändert! Anzahl: " & $iLastMonitorCount & " -> " & $iCurrentCount)

                ; Aktualisiere globale Monitor-Daten
                $g_aMonitors = $aCurrentMonitors
                $g_iMonitorCount = $iCurrentCount

                ; Monitor-Index auf gültigen Bereich begrenzen
                If $g_iCurrentScreenNumber < 1 Or $g_iCurrentScreenNumber > $iCurrentCount Then
                    $g_iCurrentScreenNumber = _GetPrimaryMonitor()
                    If $g_iCurrentScreenNumber < 1 Then $g_iCurrentScreenNumber = 1
                EndIf

                ; Berechne Skalierung neu
                _CalculateScale()

                ; Merke neue Konfiguration
                $iLastMonitorCount = $iCurrentCount
                $sLastMonitorConfig = $sCurrentConfig
            EndIf
        EndIf
    EndIf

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

    _DrawVisualization()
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
    If $g_hBitmap <> 0 Then _GDIPlus_BitmapDispose($g_hBitmap)
    $g_hBitmap = 0
    If $g_hGraphics <> 0 Then _GDIPlus_GraphicsDispose($g_hGraphics)
    $g_hGraphics = 0

    ; Gecachte Font-Familie freigeben
    _ReleaseFontFamily()

    ; GDI+ nur herunterfahren, wenn es auch gestartet wurde
    If $g_bGDIPlusStarted Then
        _GDIPlus_Shutdown()
        $g_bGDIPlusStarted = False
    EndIf
EndFunc

; Click-Handler für Visualizer
Func _OnVisualizerClick($hWnd, $iMsg, $wParam, $lParam)
    If $hWnd <> $g_hVisualizerGUI Then Return $GUI_RUNDEFMSG

    Local $iX = BitAND($lParam, 0xFFFF)
    Local $iY = BitAND(BitShift($lParam, 16), 0xFFFF)

    ; Prüfe ob Info-Button geklickt wurde
    If $iX >= $g_iVisWidth - 140 And $iX <= $g_iVisWidth - 40 And _
       $iY >= $g_iVisHeight - 45 And $iY <= $g_iVisHeight - 15 Then
        _ShowVisualizerInfo()
        Return 0
    EndIf

    ; Prüfe welcher Monitor geklickt wurde
    Local $iClickedMonitor = _GetMonitorAtVisualizerPoint($iX, $iY)
    If $iClickedMonitor > 0 Then
        $g_iCurrentScreenNumber = $iClickedMonitor
        _UpdateVisualization()
    EndIf

    Return 0
EndFunc

; MouseMove-Handler für Hover-Effekte
Func _OnVisualizerMouseMove($hWnd, $iMsg, $wParam, $lParam)
    If $hWnd <> $g_hVisualizerGUI Then Return $GUI_RUNDEFMSG

    Local $iX = BitAND($lParam, 0xFFFF)
    Local $iY = BitAND(BitShift($lParam, 16), 0xFFFF)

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

; Zeigt große Nummern auf den echten Monitoren
Func _IdentifyMonitors()
    _LogInfo("Zeige Monitor-Identifikation...")

    If Not IsArray($g_aMonitors) Then Return
    If $g_aMonitors[0][0] = 0 Then Return

    Local $aIdentifyGUIs[$g_aMonitors[0][0] + 1]
    Local $hFamily = _GetFontFamily()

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
        Local $hFont = _GDIPlus_FontCreate($hFamily, 100, 0)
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
    Local $aMonitors = _GetMonitors()
    If Not IsArray($aMonitors) Then
        MsgBox(48, "Monitor-Visualizer Info", "Keine Monitor-Daten verfügbar.")
        Return
    EndIf
    If $aMonitors[0][0] = 0 Then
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
    $sInfo &= "• Orange GUI: Ausgefahren (mit Verbindungslinie)" & @CRLF
    $sInfo &= "• Grüne GUI: Eingefahren im Monitor" & @CRLF
    $sInfo &= "• Gelber Bereich: Sichtbarer Teil (" & $g_iVisibleEdgePixels & " Pixel)" & @CRLF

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
