; ==========================================
; SliderSystem Facade
;
; Single implementation of the public _SliderSystem_* API. The UDF at the
; repository root (SliderSystem.au3) is the include path and forwards here.
;
; The host creates its own GUI and passes the handle to _SliderSystem_Init();
; every module then works on that window. The facade never changes the DPI
; awareness of the host process (see the DPI section of the README).
; ==========================================

#include-once
#include <GUIConstantsEx.au3>
#include <WindowsConstants.au3>
#include "..\includes\GlobalVars.au3"
#include "..\includes\Constants.au3"
#include "MonitorDetection.au3"
#include "Logging.au3"
#include "DpiAwareness.au3"
#include "WindowFont.au3"
#include "SliderLogic.au3"
#include "GUIControl.au3"
#include "AutoSlideMode.au3"
#include "Visualization.au3"
#include "MonitorChange.au3"

; Slider-Modi - dieselben Namen, die die drei Modus-Globalen steuern.
Global Const $SLIDER_MODE_STANDARD = "Standard"
Global Const $SLIDER_MODE_CLASSIC = "Classic"
Global Const $SLIDER_MODE_DIRECT = "Direct"
Global Const $SLIDER_MODE_CONTINUOUS = "Continuous"

Global $__SliderSystem_hTargetGUI = 0      ; Handle des Host-GUI
Global $__SliderSystem_bInitialized = False
Global $__SliderSystem_bAutoSlideIn = False
Global $__SliderSystem_bVisualizerEnabled = False
Global $__SliderSystem_bOwnsLog = False    ; Logging von der Fassade geoeffnet?

; Initialisiert das System fuer ein Host-GUI: Logging, DPI-Pruefung,
; Monitor-Erkennung und Startzustand. Das Handle wird als aktives
; Slider-Fenster uebernommen. Rueckgabe: True, sonst False mit @error
; 1 (kein Fensterhandle), 2 (Logging) oder 3 (keine Monitore).
Func _SliderSystem_Init($hGUI)
    If Not IsHWnd($hGUI) Then Return SetError(1, 0, False)

    ; Bereits initialisiert?
    If $__SliderSystem_bInitialized Then
        _SliderSystem_Cleanup()
    EndIf

    ; Logging nur dann wieder schliessen, wenn die Fassade selbst geoeffnet hat
    $__SliderSystem_bOwnsLog = ($g_hLogFile = -1)
    If Not _InitLogging() Then
        $__SliderSystem_bOwnsLog = False
        Return SetError(2, 0, False)
    EndIf

    ; DPI-Awareness des Host-Prozesses pruefen. Die UDF stellt sie nicht
    ; eigenmaechtig um - das wuerde das Layout des Hosts veraendern. Der
    ; Aufrufer kann _InitDpiAwareness() vor _SliderSystem_Init() aufrufen.
    If $g_iDpiAwarenessMode = 0 Then
        $g_iDpiAwarenessMode = _GetDpiAwarenessMode()
        If $g_iDpiAwarenessMode = 0 Then
            _LogWarning("Host-Prozess ist DPI-unaware - Monitor-Koordinaten werden von Windows virtualisiert. " & _
                        "Rufe _InitDpiAwareness() vor _SliderSystem_Init() auf, um das zu vermeiden.")
        EndIf
    EndIf

    ; Monitor-System initialisieren
    Local $aMonitors = _GetMonitors()
    If Not _IsUsableMonitorArray($aMonitors) Then Return SetError(3, 0, False)

    ; GUI-Handle speichern
    $__SliderSystem_hTargetGUI = $hGUI
    $g_hMainGUI = $hGUI

    ; Aktuelle Position ermitteln
    Local $aPos = WinGetPos($hGUI)
    If IsArray($aPos) Then
        $g_iCurrentScreenNumber = _GetMonitorAtPoint($aPos[0] + $aPos[2] / 2, $aPos[1] + $aPos[3] / 2)
    Else
        $g_iCurrentScreenNumber = 1
    EndIf
    If $g_iCurrentScreenNumber < 1 Or $g_iCurrentScreenNumber > $g_aMonitors[0][0] Then
        $g_iCurrentScreenNumber = 1
    EndIf

    ; Status initialisieren
    $g_bWindowIsOut = False
    $g_sWindowIsAt = $POS_CENTER
    $g_bIsAnimating = False
    $g_bParkedPosValid = False

    ; Modus-Flags zuruecksetzen
    $g_bClassicSliderMode = False
    $g_bDirectSlideMode = False
    $g_bContinuousSlideMode = False

    $__SliderSystem_bInitialized = True
    _LogInfo("SliderSystem initialisiert fuer GUI: " & $hGUI)

    Return SetError(0, 0, True)
EndFunc

; Gibt die Subsysteme frei, die die Fassade gestartet hat. Das Host-GUI selbst
; bleibt unberuehrt - sein Lebenszyklus liegt beim Host.
Func _SliderSystem_Cleanup()
    If $__SliderSystem_bAutoSlideIn Then
        _SetAutoSlideMode(False)
        $__SliderSystem_bAutoSlideIn = False
    EndIf

    If $__SliderSystem_bVisualizerEnabled Then
        _CloseVisualization()
        $__SliderSystem_bVisualizerEnabled = False
    EndIf

    If $__SliderSystem_bOwnsLog Then
        _LogInfo("SliderSystem cleanup abgeschlossen")
        _CloseLogging()
        $__SliderSystem_bOwnsLog = False
    EndIf

    $__SliderSystem_bInitialized = False
EndFunc

; Setzt genau einen Slider-Modus (wechselweiser Ausschluss wie in main.au3).
; Standard setzt alle Modus-Flags zurueck. @error 1: nicht initialisiert,
; @error 2: unbekannter Modus.
Func _SliderSystem_SetMode($sMode)
    If Not $__SliderSystem_bInitialized Then Return SetError(1, 0, False)

    ; Ein unbekannter Modus wird zurueckgewiesen, bevor er etwas aendert.
    Local $bKnown = ($sMode = $SLIDER_MODE_STANDARD Or $sMode = $SLIDER_MODE_CLASSIC Or _
            $sMode = $SLIDER_MODE_DIRECT Or $sMode = $SLIDER_MODE_CONTINUOUS)
    If Not $bKnown Then Return SetError(2, 0, False)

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
    EndSwitch

    _LogInfo("Slider-Modus gesetzt: " & $sMode)

    Return SetError(0, 0, True)
EndFunc

; Liest den aktiven Modus aus den Modus-Flags.
Func _SliderSystem_GetMode()
    If $g_bClassicSliderMode Then Return $SLIDER_MODE_CLASSIC
    If $g_bDirectSlideMode Then Return $SLIDER_MODE_DIRECT
    If $g_bContinuousSlideMode Then Return $SLIDER_MODE_CONTINUOUS
    Return $SLIDER_MODE_STANDARD
EndFunc

; Auto-Slide ein-/ausschalten. Reagiert erst, wenn der Host
; _CheckAutoSlide($hGUI) regelmaessig aufruft.
Func _SliderSystem_EnableAutoSlideIn($bEnable = True, $iDelay = 250)
    If Not $__SliderSystem_bInitialized Then Return SetError(1, 0, False)

    _SetAutoSlideMode($bEnable, $iDelay + 500, $iDelay)  ; DelayOut = $iDelay + 500 ms, DelayIn = $iDelay
    $__SliderSystem_bAutoSlideIn = $bEnable

    If $bEnable Then
        _LogInfo("Auto-Slide aktiviert (DelayOut=" & ($iDelay + 500) & "ms, DelayIn=" & $iDelay & "ms)")
    Else
        _LogInfo("Auto-Slide deaktiviert")
    EndIf

    Return SetError(0, 0, True)
EndFunc

; Visualizer ein-/ausschalten. Das erste Einschalten initialisiert das
; Visualizer-Fenster, das Abschalten schliesst es.
Func _SliderSystem_EnableVisualizer($bEnable = True)
    If Not $__SliderSystem_bInitialized Then Return SetError(1, 0, False)

    If $bEnable Then
        If _InitVisualization() Then
            $__SliderSystem_bVisualizerEnabled = True
            _LogInfo("Visualizer aktiviert")
            Return SetError(0, 0, True)
        Else
            Return SetError(2, 0, False)
        EndIf
    Else
        _CloseVisualization()
        $__SliderSystem_bVisualizerEnabled = False
        _LogInfo("Visualizer deaktiviert")
        Return SetError(0, 0, True)
    EndIf
EndFunc

; ==========================================
; Slide-Aktionen: jede Richtung dispatched auf den aktiven Modus und ruft
; die Modus-Funktionen aus GUIControl.au3. Ohne Modus-Flag gilt Standard.
; Erfolg meldet @error 0: die Modus-Funktionen hinterlassen ihren eigenen
; Stand von @error, der den Aufrufer nichts angeht.
; ==========================================
Func _SliderSystem_SlideLeft()
    If Not $__SliderSystem_bInitialized Then Return SetError(1, 0, False)
    If $g_bIsAnimating Then Return SetError($ERR_ANIMATION_ACTIVE, 0, False)

    If $g_bClassicSliderMode Then
        _ClassicSlideLeft()
    ElseIf $g_bDirectSlideMode Then
        _DirectSlideLeft()
    ElseIf $g_bContinuousSlideMode Then
        _ContinuousSlideLeft()
    Else
        _StandardSlideLeft()
    EndIf

    _SliderSystem_UpdateVisualizer()
    Return SetError(0, 0, True)
EndFunc

Func _SliderSystem_SlideRight()
    If Not $__SliderSystem_bInitialized Then Return SetError(1, 0, False)
    If $g_bIsAnimating Then Return SetError($ERR_ANIMATION_ACTIVE, 0, False)

    If $g_bClassicSliderMode Then
        _ClassicSlideRight()
    ElseIf $g_bDirectSlideMode Then
        _DirectSlideRight()
    ElseIf $g_bContinuousSlideMode Then
        _ContinuousSlideRight()
    Else
        _StandardSlideRight()
    EndIf

    _SliderSystem_UpdateVisualizer()
    Return SetError(0, 0, True)
EndFunc

Func _SliderSystem_SlideUp()
    If Not $__SliderSystem_bInitialized Then Return SetError(1, 0, False)
    If $g_bIsAnimating Then Return SetError($ERR_ANIMATION_ACTIVE, 0, False)

    If $g_bClassicSliderMode Then
        _ClassicSlideUp()
    ElseIf $g_bDirectSlideMode Then
        _DirectSlideUp()
    ElseIf $g_bContinuousSlideMode Then
        _ContinuousSlideUp()
    Else
        _StandardSlideUp()
    EndIf

    _SliderSystem_UpdateVisualizer()
    Return SetError(0, 0, True)
EndFunc

Func _SliderSystem_SlideDown()
    If Not $__SliderSystem_bInitialized Then Return SetError(1, 0, False)
    If $g_bIsAnimating Then Return SetError($ERR_ANIMATION_ACTIVE, 0, False)

    If $g_bClassicSliderMode Then
        _ClassicSlideDown()
    ElseIf $g_bDirectSlideMode Then
        _DirectSlideDown()
    ElseIf $g_bContinuousSlideMode Then
        _ContinuousSlideDown()
    Else
        _StandardSlideDown()
    EndIf

    _SliderSystem_UpdateVisualizer()
    Return SetError(0, 0, True)
EndFunc

; Faehrt ein ausgefahrenes Fenster wieder ein - zurueck zur Position vor dem
; Ausfahren, solange es dort noch steht. @error 1: nicht initialisiert,
; @error 2: das Fenster ist nicht ausgefahren, $ERR_ANIMATION_ACTIVE: eine
; Animation laeuft noch.
Func _SliderSystem_SlideIn()
    If Not $__SliderSystem_bInitialized Then Return SetError(1, 0, False)
    If Not $g_bWindowIsOut Then Return SetError(2, 0, False)

    Local $bResult = _SlideWindow($__SliderSystem_hTargetGUI, $g_iCurrentScreenNumber, _GetParkedSide(), $ANIM_IN)
    ; the visualizer update below would overwrite @error of the slide
    Local $iError = @error

    _SliderSystem_UpdateVisualizer()
    Return SetError($iError, 0, $bResult)
EndFunc

; ==========================================
; Statusabfragen und Anzeige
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

; Aktualisiert die Visualizer-Ansicht; False, wenn der Visualizer aus ist.
Func _SliderSystem_UpdateVisualizer()
    If Not $__SliderSystem_bVisualizerEnabled Then Return False

    _UpdateVisualization()
    Return True
EndFunc

; Zeigt eine Konfigurations-GUI mit Status, Monitor-Setup und Visualizer-Schalter.
; Laeuft im Message-Modus, auch wenn der Host im OnEvent-Modus arbeitet.
; Die Maesse stehen in Einheiten von 100 % Anzeigeskalierung und wachsen
; mit der Skalierung des Monitors, auf dem der Dialog steht (_ScaleGui) - so
; wie die Schrift.
Func _SliderSystem_ShowConfig()
    If Not $__SliderSystem_bInitialized Then Return SetError(1, 0, False)

    ; Der Dialog steht auf dem Monitor, auf dem der Slider steht: dort gilt
    ; die Anzeigeskalierung, mit der seine Masse angelegt sind. Ein Monitor
    ; mit der anderen Skalierung wuerde die Texte aus ihren Zeilen laufen
    ; lassen.
    _SetGuiScale(_GetMonitorScale($g_iCurrentScreenNumber))
    Local $iLeft = -1
    Local $iTop = -1
    If _IsUsableMonitorArray($g_aMonitors) Then
        If $g_iCurrentScreenNumber >= 1 And $g_iCurrentScreenNumber <= $g_aMonitors[0][0] Then
            $iLeft = $g_aMonitors[$g_iCurrentScreenNumber][2] + _
                     Int(($g_aMonitors[$g_iCurrentScreenNumber][0] - _ScaleGui(450)) / 2)
            $iTop = $g_aMonitors[$g_iCurrentScreenNumber][3] + _
                    Int(($g_aMonitors[$g_iCurrentScreenNumber][1] - _ScaleGui(350)) / 2)
        EndIf
    EndIf

    Local $hConfigGUI = GUICreate("Slider System Konfiguration", _ScaleGui(450), _ScaleGui(350), $iLeft, $iTop, -1, $WS_EX_TOOLWINDOW)
    GUISetBkColor(0xF0F0F0, $hConfigGUI)

    ; Titel
    Local $lblTitle = GUICtrlCreateLabel("Slider System Konfiguration", _ScaleGui(10), _ScaleGui(10), _ScaleGui(430), _ScaleGui(25), 1)

    ; Aktuelle Informationen
    Local $grpInfo = GUICtrlCreateGroup("Aktuelle Informationen", _ScaleGui(10), _ScaleGui(50), _ScaleGui(430), _ScaleGui(100))
    Local $lblMonitor = GUICtrlCreateLabel("Monitor: " & _SliderSystem_GetCurrentMonitor(), _ScaleGui(20), _ScaleGui(75), _ScaleGui(200), _ScaleGui(20))
    Local $lblStatus = GUICtrlCreateLabel("Status: " & (_SliderSystem_IsSlideOut() ? "OUT" : "IN"), _ScaleGui(20), _ScaleGui(95), _ScaleGui(200), _ScaleGui(20))
    Local $lblPosition = GUICtrlCreateLabel("Position: " & _SliderSystem_GetSlidePosition(), _ScaleGui(20), _ScaleGui(115), _ScaleGui(200), _ScaleGui(20))
    Local $lblMode = GUICtrlCreateLabel("Modus: " & _SliderSystem_GetMode(), _ScaleGui(20), _ScaleGui(135), _ScaleGui(200), _ScaleGui(20))

    ; Monitor-Informationen: die Geometrie, mit der der Slider gerade arbeitet.
    ; Eine Neuerkennung an dieser Stelle wuerde die Monitor-Nummern verschieben.
    Local $aMonitors = $g_aMonitors
    If Not _IsUsableMonitorArray($aMonitors) Then $aMonitors = _GetMonitorsFallback()
    Local $grpSetup = GUICtrlCreateGroup("Monitor-Setup", _ScaleGui(10), _ScaleGui(160), _ScaleGui(430), _ScaleGui(100))
    Local $sMonitorInfo = "Erkannte Monitore: " & $aMonitors[0][0] & @CRLF
    For $i = 1 To $aMonitors[0][0]
        $sMonitorInfo &= "Monitor " & $i & ": " & $aMonitors[$i][0] & "x" & $aMonitors[$i][1] & " @ " & $aMonitors[$i][2] & "," & $aMonitors[$i][3] & @CRLF
    Next
    Local $edtMonitors = GUICtrlCreateEdit($sMonitorInfo, _ScaleGui(20), _ScaleGui(185), _ScaleGui(410), _ScaleGui(70), BitOR(0x0004, 0x0800))  ; ES_MULTILINE | ES_READONLY

    ; Funktionen
    Local $grpFunctions = GUICtrlCreateGroup("Funktionen", _ScaleGui(10), _ScaleGui(270), _ScaleGui(430), _ScaleGui(50))
    Local $btnVisualizer = GUICtrlCreateButton("Visualizer Ein/Aus", _ScaleGui(20), _ScaleGui(290), _ScaleGui(120), _ScaleGui(25))
    Local $btnClose = GUICtrlCreateButton("Schliessen", _ScaleGui(350), _ScaleGui(290), _ScaleGui(80), _ScaleGui(25))

    ; Die Schriften des Dialogs entstehen mit der DPI des Monitors, auf dem
    ; er steht - sonst waeren sie auf einem Monitor mit grosser Skalierung
    ; winzig klein in einem grossen Fenster.
    Local $iDpi = _GetWindowDpi($hConfigGUI)
    For $i = 0 To 4
        _SetWindowFont($lblMonitor, 9, 400, "Segoe UI", $iDpi)
    Next
    _SetWindowFont($lblTitle, 12, 800, "Segoe UI", $iDpi)
    _SetWindowFont($lblMonitor, 9, 400, "Segoe UI", $iDpi)
    _SetWindowFont($lblStatus, 9, 400, "Segoe UI", $iDpi)
    _SetWindowFont($lblPosition, 9, 400, "Segoe UI", $iDpi)
    _SetWindowFont($lblMode, 9, 400, "Segoe UI", $iDpi)
    _SetWindowFont($edtMonitors, 9, 400, "Segoe UI", $iDpi)
    _SetWindowFont($btnVisualizer, 9, 400, "Segoe UI", $iDpi)
    _SetWindowFont($btnClose, 9, 400, "Segoe UI", $iDpi)

    GUISetState(@SW_SHOW, $hConfigGUI)

    ; Event-Loop fuer Config-GUI (funktioniert auch im OnEvent Mode)
    Local $iOldMode = Opt("GUIOnEventMode", 0)  ; Temporaer auf Message Mode

    While 1
        Local $msg = GUIGetMsg()

        Switch $msg
            Case $GUI_EVENT_CLOSE, $btnClose
                ExitLoop

            Case $btnVisualizer
                ; EnableVisualizer() setzt das Flag selbst - auch wenn das
                ; Oeffnen scheitert, bleibt es dann beim Zustand des Fensters.
                _SliderSystem_EnableVisualizer(Not $__SliderSystem_bVisualizerEnabled)
        EndSwitch

        Sleep(20)
    WEnd

    Opt("GUIOnEventMode", $iOldMode)  ; Zurueck zum vorherigen Mode

    GUIDelete($hConfigGUI)
    Return SetError(0, 0, True)
EndFunc

; Prueft, ob sich das Monitor-Layout geaendert hat, und haelt den internen
; Zustand bei Bedarf aktuell. Der Host sollte das regelmaessig aufrufen
; (z. B. einmal pro Sekunde) oder _RegisterMonitorChangeHandler() verwenden.
; True: Layout hat sich geaendert und wurde uebernommen, False: unveraendert.
Func _SliderSystem_RefreshMonitors()
    If Not $__SliderSystem_bInitialized Then Return SetError(1, 0, False)

    Return _CheckMonitorLayoutChange()
EndFunc
