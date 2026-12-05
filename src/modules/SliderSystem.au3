; ==========================================
; SliderSystem Facade
;
; Kompakte Einbinde-API fuer Host-Anwendungen, wie sie die README
; dokumentiert. Jeder Wrapper ruft ausschliesslich Funktionen und
; globale Variablen der bestehenden Module auf - hier gibt es keine
; eigene Logik, nur Mode-Dispatch und Initialisierung.
;
; Der Host erstellt sein eigenes GUI und uebergibt das Handle an
; _SliderSystem_Init(); alle Module arbeiten danach auf diesem Fenster.
; ==========================================

#include-once
#include "..\includes\GlobalVars.au3"
#include "..\includes\Constants.au3"
#include "MonitorDetection.au3"
#include "Logging.au3"
#include "DpiAwareness.au3"
#include "ConfigManager.au3"
#include "SliderLogic.au3"
#include "GUIControl.au3"
#include "AutoSlideMode.au3"
#include "Visualization.au3"
#include "MonitorChange.au3"

; Slider-Modi - dieselben Namen, die main.au3 loggt und die
; drei Modus-Globalen in GlobalVars.au3 steuern.
Global Const $SLIDER_MODE_STANDARD = "Standard"
Global Const $SLIDER_MODE_CLASSIC = "Classic"
Global Const $SLIDER_MODE_DIRECT = "Direct"
Global Const $SLIDER_MODE_CONTINUOUS = "Continuous"

; Initialisiert das System fuer ein Host-GUI: Logging, DPI-Awareness,
; Monitor-Erkennung, Konfiguration, Visualizer und Layout-Handler.
; Das Handle wird als aktives Slider-Fenster uebernommen.
Func _SliderSystem_Init($hGUI)
    If IsHWnd($hGUI) Then $g_hMainGUI = $hGUI

    If Not _InitLogging() Then Return False
    _InitDpiAwareness()

    Local $aMonitors = _GetMonitors()
    If Not _IsUsableMonitorArray($aMonitors) Then
        _LogError("SliderSystem: keine Monitore erkannt")
        Return False
    EndIf

    If Not _LoadConfig() Then
        _LogError("SliderSystem: Konfiguration konnte nicht geladen werden")
        Return False
    EndIf

    If $g_iCurrentScreenNumber < 1 Or $g_iCurrentScreenNumber > $aMonitors[0][0] Then
        _LogWarning("SliderSystem: ungueltiger Monitor-Index " & $g_iCurrentScreenNumber & " - verwende Monitor 1")
        $g_iCurrentScreenNumber = 1
        $g_iLastMonitor = 1
    EndIf

    If Not _InitVisualization() Then
        _LogWarning("SliderSystem: Visualizer nicht initialisierbar - Fahrt ohne Visualizer fort")
    EndIf

    _RegisterMonitorChangeHandler($g_hMainGUI)
    Return True
EndFunc

; Gibt alle Subsysteme frei, die die Fassade gestartet hat.
; Das Host-GUI selbst bleibt unberuehrt - sein Lebenszyklus liegt beim Host.
Func _SliderSystem_Cleanup()
    _SaveConfig()
    _SetAutoSlideMode(False)
    _CloseVisualization()
    Return True
EndFunc

; Setzt genau einen Slider-Modus (wechselweiser Ausschluss wie in
; main.au3). Standard setzt alle Modus-Flags zurueck.
Func _SliderSystem_SetMode($sMode)
    $g_bClassicSliderMode = False
    $g_bDirectSlideMode = False
    $g_bContinuousSlideMode = False

    Switch $sMode
        Case $SLIDER_MODE_CLASSIC
            $g_bClassicSliderMode = True
        Case $SLIDER_MODE_DIRECT
            $g_bDirectSlideMode = True
        Case $SLIDER_MODE_CONTINUOUS
            $g_bContinuousSlideMode = True
        Case $SLIDER_MODE_STANDARD
            ; alle Flags aus = Standard
        Case Else
            _LogWarning("SliderSystem: unbekannter Modus '" & $sMode & "'")
            Return False
    EndSwitch

    Return True
EndFunc

; Liest den aktiven Modus aus den Modus-Flags.
Func _SliderSystem_GetMode()
    If $g_bClassicSliderMode Then Return $SLIDER_MODE_CLASSIC
    If $g_bDirectSlideMode Then Return $SLIDER_MODE_DIRECT
    If $g_bContinuousSlideMode Then Return $SLIDER_MODE_CONTINUOUS
    Return $SLIDER_MODE_STANDARD
EndFunc

; Auto-Slide ein-/ausschalten; reagiert erst, wenn der Host
; _CheckAutoSlide($hGUI) regelmaessig aufruft.
Func _SliderSystem_EnableAutoSlideIn($bEnable = True, $iDelay = 250)
    If $bEnable Then
        Return _SetAutoSlideMode(True, 500, $iDelay)
    EndIf
    Return _SetAutoSlideMode(False)
EndFunc

; Visualizer ein-/ausschalten. Das erste Einschalten initialisiert
; das Visualizer-Fenster, das Abschalten schliesst es.
Func _SliderSystem_EnableVisualizer($bEnable = True)
    If $bEnable Then
        If IsHWnd($g_hVisualizerGUI) Then Return True
        Return _InitVisualization()
    EndIf
    _CloseVisualization()
    Return True
EndFunc

; Oeffnet die Konfigurationsdatei - derselbe Weg wie im Tray-Menue
; der Hauptanwendung.
Func _SliderSystem_ShowConfig()
    ShellExecute($g_sConfigFile)
    Return @error = 0
EndFunc

; Aktualisiert die Visualizer-Ansicht manuell.
Func _SliderSystem_UpdateVisualizer()
    Return _UpdateVisualization()
EndFunc

; ==========================================
; Slide-Aktionen: dispatch auf den aktiven Modus.
; Jeder Zweig ruft eine der real existierenden Modus-Funktionen aus
; GUIControl.au3; ohne gesetztes Modus-Flag gilt Standard.
; ==========================================
Func _SliderSystem_SlideLeft()
    If $g_bClassicSliderMode Then Return _ClassicSlideLeft()
    If $g_bDirectSlideMode Then Return _DirectSlideLeft()
    If $g_bContinuousSlideMode Then Return _ContinuousSlideLeft()
    Return _StandardSlideLeft()
EndFunc

Func _SliderSystem_SlideRight()
    If $g_bClassicSliderMode Then Return _ClassicSlideRight()
    If $g_bDirectSlideMode Then Return _DirectSlideRight()
    If $g_bContinuousSlideMode Then Return _ContinuousSlideRight()
    Return _StandardSlideRight()
EndFunc

Func _SliderSystem_SlideUp()
    If $g_bClassicSliderMode Then Return _ClassicSlideUp()
    If $g_bDirectSlideMode Then Return _DirectSlideUp()
    If $g_bContinuousSlideMode Then Return _ContinuousSlideUp()
    Return _StandardSlideUp()
EndFunc

Func _SliderSystem_SlideDown()
    If $g_bClassicSliderMode Then Return _ClassicSlideDown()
    If $g_bDirectSlideMode Then Return _DirectSlideDown()
    If $g_bContinuousSlideMode Then Return _ContinuousSlideDown()
    Return _StandardSlideDown()
EndFunc

; ==========================================
; Statusabfragen: spiegeln die Globalen, mit denen auch die
; Hauptanwendung und die Tests ihren Zustand melden.
; ==========================================
Func _SliderSystem_GetCurrentMonitor()
    Return $g_iCurrentScreenNumber
EndFunc

Func _SliderSystem_IsSlideOut()
    Return $g_bWindowIsOut
EndFunc

Func _SliderSystem_GetSlidePosition()
    Return $g_sWindowIsAt
EndFunc

; Erzwingt eine Monitor-Neuerkennung und Ordnet das aktive Fenster
; dem neuen Layout zu.
Func _SliderSystem_RefreshMonitors()
    Return _RefreshMonitorLayout()
EndFunc
