#include-once

; ==========================================
; Globale Variablen für GUI-Slider
; ==========================================

#Region Global Variables - Slider Core
Global $g_nMsg                           ; Message handler
Global $g_bWindowIsOut = False           ; Status: Fenster ausgefahren
Global $g_sWindowIsAt = "Top"            ; Position des Fensters
Global $g_iCurScreenX                    ; Aktuelle Screen X-Position
Global $g_iCurScreenY                    ; Aktuelle Screen Y-Position
Global $g_iCurScreenWidth                ; Aktuelle Screen Breite
Global $g_iCurScreenHeight               ; Aktuelle Screen Höhe
Global $g_iCurrentScreenNumber = 1       ; Aktuelle Monitor-Nummer
Global $g_sSwitchSide = "Top"            ; Seite für den Wechsel
#EndRegion Global Variables - Slider Core

#Region Global Variables - Monitor Management
Global $g_aMonitors[1][4]                ; Array mit Monitor-Informationen
Global $g_iMonitorCount = 0              ; Anzahl der erkannten Monitore
Global $g_hMainGUI                       ; Handle des Haupt-GUI
Global $g_bCloseRequested = False        ; Schließwunsch von außen (WM_CLOSE) gemeldet, noch nicht erledigt
Global $g_iGUIWidth = 400                ; GUI Breite (Standard)
Global $g_iGUIHeight = 300               ; GUI Höhe (Standard)

; Physisches Monitor-Mapping (Windows-Nummer -> Physische Position)
Global $g_aPhysicalMapping[1][3]         ; [PhysischePosition][0=WindowsNummer, 1=X-Position, 2=Beschreibung]
Global $g_iPhysicalMappingCount = 0      ; Anzahl Einträge im physischen Mapping
Global $g_aMonitorHandles[1]             ; HMONITOR je Monitor-Index (für DPI-Abfragen)
#EndRegion Global Variables - Monitor Management

#Region Global Variables - Animation
Global $g_iAnimationSpeed = 20           ; Animationsgeschwindigkeit (ms)
Global $g_iSlideSteps = 10               ; Anzahl der Animationsschritte
Global $g_bIsAnimating = False           ; Animation läuft gerade
Global $g_iVisibleEdgePixels = 8         ; Sichtbarer Rand in Pixel beim Ausfahren
Global $g_aParkedPos[4] = [0, 0, 0, 0]   ; Fensterposition vor dem Ausfahren (X, Y, Breite, Höhe)
Global $g_bParkedPosValid = False        ; $g_aParkedPos enthält eine gültige Position
Global $g_aParkTarget[2] = [0, 0]        ; Parkziel des letzten Ausfahrens (X, Y)
#EndRegion Global Variables - Animation

#Region Global Variables - Configuration
Global $g_sConfigFile = @ScriptDir & "\config\settings.ini"
Global $g_sLastPosition = "Center"       ; Letzte gespeicherte Position
Global $g_iLastMonitor = 1               ; Letzter verwendeter Monitor
Global $g_bClassicSliderMode = False     ; Klassischer Slider-Modus (2 Klicks)
Global $g_bDirectSlideMode = False       ; Direct Slide Modus (ignoriert Nachbarn)
Global $g_bContinuousSlideMode = False   ; Continuous Slide Modus (kontinuierliche Fahrt)
Global $g_bAutoSlideMode = False         ; Auto-Slide Modus (automatisches Ein-/Ausfahren)
Global $g_bVisualizerEnabled = True      ; Visualizer aktiviert
#EndRegion Global Variables - Configuration

#Region Global Variables - Auto-Slide
Global $g_bAutoSlideActive = False       ; Auto-Slide aktiv
Global $g_iAutoSlideDelayOut = 500       ; Verzögerung vor Slide-Out (ms)
Global $g_iAutoSlideDelayIn = 200        ; Verzögerung vor Slide-In (ms)
#EndRegion Global Variables - Auto-Slide

#Region Global Variables - Display Environment
Global $g_iDpiAwarenessMode = 0          ; Effektiver DPI-Modus (siehe DpiAwareness.au3)
Global $g_bDpiAwarenessInitialized = False ; Wurde die DPI-Awareness bereits gesetzt?
Global $g_fMonitorCoordinateScale = 1.0  ; Faktor Monitor-Rechtecke -> Fenster-Koordinaten
Global $g_sMonitorLayoutFingerprint = "" ; Signatur des zuletzt angewendeten Monitor-Layouts
Global $g_bMonitorChangeHandlerActive = False ; Handler fuer Anzeigeraenderungen registriert?
Global $g_iMonitorChangeCount = 0        ; Anzahl erkannter Monitor-Layout-Aenderungen
#EndRegion Global Variables - Display Environment

#Region Global Variables - GUI Controls
Global $g_idLblMonitorInfo               ; Label für Monitor-Information
Global $g_idLblStatus                    ; Status-Label
Global $g_idBtnLeft                      ; Button Links
Global $g_idBtnRight                     ; Button Rechts
Global $g_idBtnUp                        ; Button Oben
Global $g_idBtnDown                      ; Button Unten
Global $g_idBtnCenter                    ; Button Zentrieren

; Auto-Slide Flags
Global $g_bAutoSlideActive_Internal = False  ; Verhindert Überschreibung von g_sSwitchSide
#EndRegion Global Variables - GUI Controls
