# Architektur-Dokumentation

## Überblick

Das GUI-Slider-MultiMonitor System basiert auf einer modularen Architektur mit klarer Trennung der Verantwortlichkeiten.

## Module-Struktur

### 1. Kern-Module

#### MonitorDetection.au3
- **Zweck**: Erkennung und Verwaltung aller angeschlossenen Monitore
- **Hauptfunktionen**:
  - `_GetMonitors()`: Erkennt alle Monitore
  - `_GetPrimaryMonitor()`: Ermittelt den Hauptmonitor
  - `_GetMonitorAtPoint()`: Findet Monitor an bestimmter Position
  - `_HasAdjacentMonitor()`: Prüft angrenzende Monitore

#### SliderLogic.au3
- **Zweck**: Implementierung der Slider-Animation und -Logik
- **Hauptfunktionen**:
  - `_SlideWindow()`: Haupt-Slider-Funktion - fährt in einem Lauf mit
    `$g_iSlideSteps` Schritten zum Park- oder Einfahr-Ziel und setzt `@error`
    auf jedem Ausstieg (0 im Erfolgsfall)
  - `_DetermineSlideDirection()`: Automatische Richtungsbestimmung
  - `_MoveToNextMonitor()`: Monitor-Wechsel
  - `_ToggleSlide()`: Umschalten ein/aus; fährt von der Seite ein, an der das
    Fenster geparkt ist
  - `_IsWindowOutOfBounds()`: verloren-Prüfung, park-bewusst (siehe unten)
  - `_RecoverLostWindow()`: holt ein verlorenes Fenster zurück - auf Wunsch
    (Hotkey, Tray) auch ein geparktes

#### SlideGeometry.au3
- **Zweck**: Reine Koordinaten-Mathematik des Parkens und Einfahrens, ohne
  Win32-Aufrufe. Das Referenzmodell in `tests/tools/geometry_model.py` ist
  die Spezifikation; `tests/test_slide_geometry.au3` prüft dieselben Fälle
  mit eingespeisten Monitor-Layouts.
- **Hauptfunktionen**:
  - `_GetParkPosition()`: Parkziel an einer Kante - `$g_iVisibleEdgePixels`
    bleiben auf dem Monitor
  - `_ParkWindow()`: Parkzustand beim Ausfahren. Die Position vor dem
    Ausfahren wird gemerkt, solange das Fenster eingefahren ist; das Parkziel
    wird immer gespeichert
  - `_GetSlideInPosition()`: Einfahr-Ziel. Steht das Fenster noch auf dem
    gespeicherten Parkziel und ist die gemerkte Position erreichbar, kehrt es
    dorthin zurück - sonst 50 px innerhalb der Kante
  - `_GetVisibleExtent()`: sichtbare Länge eines Fensters über alle Monitore
    hinweg (Vereinigung, je Achse)
  - `_IsRectOutOfBounds()`: verloren-Regel unabhängig vom Parkzustand -
    mindestens `$MIN_VISIBLE_PIXELS` (100 px) je Achse sichtbar

#### SliderSystem.au3 (Fassade)
- **Zweck**: Die einzige Implementierung der öffentlichen
  `_SliderSystem_*`-API. Die Datei `SliderSystem.au3` im Wurzelverzeichnis
  bindet nur sie ein.
- **Hauptfunktionen**:
  - `_SliderSystem_Init($hGUI)`: übernimmt das Fenster des Host, öffnet das
    Log, wenn noch keines offen ist, prüft die DPI-Awareness (Warnung bei
    einem DPI-unaware Host) und erkennt die Monitore. Sie lädt keine
    Konfiguration und meldet keinen Layout-Handler an
  - `_SliderSystem_SlideLeft/Right/Up/Down()`: werten den aktiven Modus aus
    und rufen die Modus-Funktionen aus `GUIControl.au3`. Anfragen vor der
    Initialisierung (`@error` 1) oder während einer Animation
    (`$ERR_ANIMATION_ACTIVE`) werden verworfen
  - `_SliderSystem_SlideIn()`: fährt ein geparktes Fenster ein
  - `_SliderSystem_Cleanup()`: gibt die Subsysteme frei, die die Fassade
    gestartet hat; das Host-Fenster bleibt
- **Guard**: `API001` bis `API007` erzwingen genau eine Implementierung und
  den Abgleich mit der README in beide Richtungen

#### AutoSlideMode.au3
- **Zweck**: Automatisches Ein-/Ausfahren abhängig von der Mausposition
- **Hauptfunktionen**:
  - `_SetAutoSlideMode()`: Auto-Slide aktivieren/deaktivieren
  - `_CheckAutoSlide()`: Zyklische Prüfung (Maus über GUI/Rand?)
  - `_IsMouseOverVisibleEdge()`: Erkennung des sichtbaren Randes

#### MainWindow.au3
- **Zweck**: Das Hauptfenster der App bauen - Titel, Monitor-Info, die fünf
  Buttons und die Statuszeile
- **Hauptfunktion**: `_CreateMainGUI()`. Die Maße stehen in Einheiten von
  100 % Anzeigeskalierung und wachsen über `_ScaleGui()` (DpiAwareness.au3) -
  so wie eine Schrift in Punkt
- **Warum eine eigene Datei**: Die Ereignisse des Fensters verbindet
  `main.au3` mit den Funktionen in `GUIControl.au3`. Stünden sie hier, wären
  sie für AutoIt undefiniert, das jede Datei für sich prüft

#### WindowPlacement.au3
- **Zweck**: Ein Fenster auf einen Monitor bringen
- **Hauptfunktion**: `_CenterOnMonitor($hWindow, $iMonitor)`: zentriert das
  Fenster auf einem Monitor, setzt den aktiven Monitor und beendet den
  Parkzustand. Ein ungültiger Monitor fällt auf den primären zurück
- **Warum eine eigene Datei**: Auch der Visualizer setzt einen Klick auf einen
  Monitor so um - und `SliderLogic.au3` bindet den Visualizer ein

#### GUIControl.au3
- **Zweck**: Hier laufen die Ereignisse der App zusammen
- **Hauptfunktionen**:
  - `_OnButtonLeft()` bis `_OnButtonCenter()`, `_OnPrimaryDown()`: die fünf
    Buttons und das Ziehen am Fenster
  - `_RegisterHotkeys()` und die `_Hotkey*()`-Funktionen
  - `_StandardSlide*()`, `_ClassicSlide*()`, `_DirectSlide*()`,
    `_ContinuousSlide*()`: die vier Richtungen je Modus; die Fassade ruft
    sie auf
  - `_SmartMoveToMonitor()`, `_AnimatedMoveToMonitor()`: der Weg von einem
    Monitor zum anderen
  - `_ShowGUI()`, `_HideGUI()`, `_PositionAtEdge()`, `_FastMoveToMonitor()`,
    `_CheckAutoSlideIn()`, `_UpdateMonitorInfo()`,
    `_UpdateCurrentMonitor()`, `_UpdateStatus()`

#### ConfigManager.au3
- **Zweck**: Die INI-Konfiguration der App lesen, prüfen, schreiben,
  exportieren und importieren
- **Hauptfunktionen**: `_LoadConfig()`, `_SaveConfig()`,
  `_CreateDefaultConfig()`, `_GetConfigValue()`, `_SetConfigValue()`,
  `_GetHotkeys()`, `_GetBehaviorSettings()`, `_ValidateConfig()`,
  `_ExportConfig()`, `_ImportConfig()`, `_ResetConfig()`

#### Logging.au3
- **Zweck**: Ein Log für die App und die UDF, mit Rotation
- **Hauptfunktionen**: `_InitLogging()`, `_CloseLogging()`,
  `_RotateLogFile()`, `_LogMessage()`, `_LogError()`, `_LogWarning()`,
  `_LogInfo()`, `_LogDebug()`, `_LogMonitorInfo()`,
  `_LogWindowPosition()`, `_LogSlideOperation()`

#### Visualisierung (4 Module)
Die Visualisierung ist bewusst getrennt, damit Geometrie, Zeichnen,
Lebenszyklus und der Wechsel eines Frames unabhängig testbar bleiben. Alles
rechnet in den Einheiten eines
festen Layouts von 600 × 400; die Anzeigeskalierung kommt nur über den
Faktor `$g_fVisFactor` hinein.

- **VisualizationLayout.au3** – Geometrie
  - `_CalculateScale()`, `_CalculateMonitorScaling()`: Skalierung/DPI
  - `_BuildVisualLayout()`: EIN Layout für Zeichnen **und** Hit-Test - die
    Monitore so, wie Windows sie anordnet: ein Faktor für alle, eine Lücke
    bleibt eine Lücke, die Karte liegt mittig
  - `_GetMonitorAtVisualizerPoint()`: Klick-Zuordnung
  - `_GetWindowMarkerRect()`, `_GetVisibleSliverRect()`, `_GetParkEdgePoint()`:
    Rechteck des Slider-Fensters in der Karte, der Rand, der beim Parken
    sichtbar bleibt, und der Monitor, an dem es parkt
- **VisualizationDraw.au3** – GDI+
  - `_DrawVisualization()`, `_DrawMonitors()`, `_DrawGUIWindow()`
  - `_GetFontFamily()` / `_ReleaseFontFamily()`: Font-Familie wird genau
    einmal erzeugt und einmal freigegeben (kein Handle-Leak pro Frame)
  - `_CreateVisualizerFont()`: Schriften in Pixeln statt in Punkt. GDI+ rechnet
    Punkt über das DPI des Prozesses um - im DPI-aware Prozess war bei 200 %
    jeder Text doppelt so groß wie sein Platz im Layout
  - `_GetWindowMarker()`: sagt Zeichnen und Nummer, wo das Slider-Fenster
    liegt. Die Nummer eines Monitors steht oben links in seinem Rechteck und
    wird um dieses Rechteck ausgeschnitten (Clip), damit sie nicht durch den
    halbtransparenten Marker scheint
- **Visualization.au3** – Steuerung
  - `_InitVisualization()`, `_UpdateVisualization()`, `_CloseVisualization()`
  - `_GetVisualizerFactor()`: DPI des primären Monitors / 96, geklemmt auf
    1,0 bis 5,0. `_VisPixels()` und `_VisUnits()` rechnen zwischen den
    Einheiten des Layouts und den Pixeln des Fensters.
  - **Warum Faktor**: Fenster, Bild und Schriften wachsen mit der
    Anzeigeskalierung, eine Welt-Transformation hält das Zeichnen in den
    Einheiten des Layouts. Die Fensternachrichten der Maus zählen in Pixeln
    des Fensters; die Handler rechnen sie zurück.
  - `_OnVisualizerEraseBkgnd()`: auf `WM_ERASEBKGND` zeigt das Fenster die
    Kopie des letzten ganzen Frames (`$g_hPresentBitmap`) - nie den Puffer,
    der gerade halb gezeichnet sein könnte. `_DrawVisualization()` zeichnet
    erst den Puffer, macht ihn zur Kopie und zeigt die Kopie
  - Fensternachrichten (`WM_LBUTTONDOWN`, `WM_MOUSEMOVE`, `WM_MOUSELEAVE`,
    `WM_ERASEBKGND`)
- **VisualizationFrame.au3** – der Wechsel eines Frames
  - `_VisualFrameKey()`: alles, wovon ein Bild abhängt, als Text - Faktor und
    Größe des Bildes, die Monitore mit ihrer Skalierung, der aktuelle und der
    Monitor unter der Maus, Parkzustand, sichtbarer Rand und Rechteck des
    Slider-Fensters
  - `$g_sVisualFrameDrawn`: der Schlüssel des zuletzt gezeichneten Frames.
    `_UpdateVisualization()` nimmt den Schlüssel vor dem Zeichnen und merkt
    ihn danach; `_CloseVisualization()` setzt ihn zurück. Die Hauptschleife
    fragt alle 100 ms nach einem Update - vorher zeichnete jedes davon einen
    ganzen Frame, in Ruhe 5 bis 7 % eines Kerns der kompilierten App
  - Die Regeln `FRAME001` und `FRAME002` des Analyzers prüfen, dass der
    Schlüssel jeden Eingang des Zeichnens nennt und dass das Update ihn vor
    dem Zeichnen nimmt

#### DpiAwareness.au3
- **Zweck**: DPI-Awareness des Prozesses und Koordinatenraum der Monitore
- **Hauptfunktionen**:
  - `_InitDpiAwareness()`: setzt PER_MONITOR_AWARE_V2 (Fallback: PER_MONITOR,
    dann SYSTEM). Wird nur von der eigenständigen App aufgerufen – eine UDF
    darf die Awareness des Host-Prozesses nicht umstellen.
  - `_GetDpiAwarenessMode()`: misst den effektiven Modus (ein Manifest im
    Host kann ihn schon vorgegeben haben)
  - `_GetMonitorDpi()`: DPI eines Monitors (0 = nicht ermittelbar)
  - `_GetMonitorCoordinateScale()`: Faktor zwischen den physischen
    Monitor-Rechtecken und dem Koordinatenraum der Fenster-APIs
  - `_GetGuiScale()`, `_ScaleGui()`: Größe der eigenen Fenster. `_GetGuiScale()`
    liest die DPI einmal pro Prozess: Hauptfenster und Konfigurationsdialog
    wachsen mit der System-Skalierung, nicht mit der ihres Monitors
- **Warum**: `GetMonitorInfo` liefert physische Pixel, `WinGetPos` und
  `MouseGetPos` liefern in einem DPI-unaware Prozess virtualisierte
  Koordinaten. Wer beide direkt vergleicht, verfehlt Slide-Ziel und
  Visible-Edge um genau den Skalierungsfaktor. Der Faktor wird gemessen,
  nicht angenommen: virtueller Desktop aus den System-Metriken gegen die
  Union der Monitor-Rechtecke.

#### MonitorChange.au3
- **Zweck**: Laufzeit-Änderungen des Monitor-Layouts erkennen und auffangen
- **Hauptfunktionen**:
  - `_GetMonitorLayoutFingerprint()`: stabile Signatur des Layouts
  - `_ProbeMonitorLayout()`: liest das aktuelle Layout ohne den internen
    Zustand zu verändern (Vergleich, bevor die autoritative Erkennung
    die globalen Daten überschreibt)
  - `_CheckMonitorLayoutChange()`: Abgleich in der Hauptschleife
  - `_RefreshMonitorLayout()`: Neuerkennung und Abgleich des Zustands –
    aktiver Monitor wird am identischen Rechteck wiedererkannt, sonst über
    die Fensterposition, sonst über den primären Monitor
  - `_RegisterMonitorChangeHandler()`: `WM_DISPLAYCHANGE`/`WM_DEVICECHANGE`
- **Zwei Erkennungswege**: die Nachricht meldet sofort, der Abgleich in der
  Hauptschleife ist der garantierte Weg – `WM_DISPLAYCHANGE` kommt nicht in
  jeder Umgebung an (abgeschirmte Sitzung, entfernter Desktop, manche
  Virtual-Display-Treiber).
- **Ein Eigentümer**: Die Monitor-Geometrie pflegt dieses Modul. Der
  Visualizer zeichnet sie nur.

#### CloseRequest.au3
- **Zweck**: Die App beenden, wenn ein anderes Programm sie um Schließen
  bittet (`WinClose()`, `taskkill` ohne `/F`, Abmelden) – und die ESC-Taste
  trotzdem fernhalten
- **Hauptfunktionen**:
  - `_RegisterCloseRequestHandler()`: registriert den Handler für `WM_CLOSE`
  - `_OnCloseRequest()`: merkt den Wunsch für das Hauptfenster und kehrt
    sofort zurück
  - `_CloseRequested()`: fragt den Wunsch ab und erledigt ihn – Aufruf in
    der Hauptschleife, die dann `_OnClose()` ruft
- **Warum ein eigener Weg**: `Opt("GUICloseOnESC", 0)` in `main.au3` wirkt
  weiter als auf die ESC-Taste: AutoIt reicht dann auch `WM_CLOSE` nicht
  mehr als `$GUI_EVENT_CLOSE` weiter. Gemessen auf dem Gate, als Skript und
  kompiliert: Mit der Option endet die App auf `WM_CLOSE` nicht, mit dem
  Standard der Option schon; `SC_CLOSE` (Alt+F4) beendet sie in beiden
  Fällen. Der registrierte Handler schließt die Lücke, ohne die Option
  aufzugeben. Beendet wird aus der Hauptschleife, nicht aus dem
  Nachrichtenhandler heraus.
- **Geprüft durch**: `tests/exe_smoke.au3` lässt je eine frisch gestartete
  Kopie mit `WM_CLOSE` und mit `SC_CLOSE` enden und verlangt Exit-Code 0
  sowie genau einen Lauf der Schließen-Routine im Log.

#### MonitorDetection.au3 – DEVMODEW
`_DevModeStruct()` bildet `DEVMODEW` exakt ab (220 Bytes unter x64).
Entscheidend: `dmPosition` liegt **an Offset 76** und ist ein **signierter
LONG**. Monitore links von oder oberhalb des primären Monitors haben negative
Koordinaten; ein `dword` würde daraus riesige positive Werte machen und jede
Positionslogik zerstören. Zusätzlich muss `dmSize` exakt 220 sein, sonst
schlägt `EnumDisplaySettingsW` fehl.

### 2. Include-Dateien

#### GlobalVars.au3
- Zentrale Verwaltung aller globalen Variablen
- Kategorisiert in:
  - Slider Core Variablen
  - Monitor Management
  - Animation
  - Konfiguration

#### Constants.au3
- Alle System-Konstanten
- Kategorien:
  - Window Positions
  - Animation
  - Monitor Detection
  - GUI Defaults
  - Error Codes
  - DPI Awareness

### 3. Datenfluss

```
DPI-Awareness (einmalig, vor der ersten Koordinate)
       ↓
Monitor-Erkennung  →  Umrechnung in den Fenster-Koordinatenraum
       ↓
Monitor-Array (g_aMonitors)
       ↓
Slider-Logik
       ↓
GUI-Bewegung

Monitor-Layout-Änderung (WM_DISPLAYCHANGE oder Abgleich)
       ↓
Neuerkennung → aktiver Monitor neu zugeordnet → Visualizer aktualisiert
       ↓
verloren-Prüfung: minimierte Fenster werden übersprungen,
geparkte Fenster bleiben, solange ihr sichtbarer Rand auf einem Monitor liegt
```

### 3b. Park-Lebenszyklus

```
Ausfahren  (_ParkWindow)        Position merken (nur wenn eingefahren),
                                  Parkziel speichern
       ↓
geparkt                          Kein Automatismus holt das Fenster ein:
                                  Hauptschleife, Layout-Wechsel und Auto-Slide
                                  lassen es liegen
       ↓
Einfahren (_GetSlideInPosition)  noch auf dem Parkziel? → gemerkte Position
                                  sonst                → 50 px innerhalb der Kante
```

Ein geparktes Fenster zeigt nur `$g_iVisibleEdgePixels` (Standard 8 px).
Verloren ist es erst, wenn sein sichtbarer Rand keinen Monitor mehr
berührt - etwa wenn der Monitor abgezogen wird, an dem es hängt. Ein nicht
geparktes Fenster gilt ab weniger als 100 sichtbaren Pixeln auf einer Achse
als verloren.

### 4. Animation-System

1. **Initialisierung**: Position und Richtung bestimmen
2. **Berechnung**: Start- und Endpunkte kalkulieren
3. **Animation**: Schrittweise Bewegung
4. **Finalisierung**: Status aktualisieren

### 5. Monitor-Übergangs-Logik

#### Horizontale Bewegung (Links/Rechts)
- Prüfung auf angrenzende Monitore
- Direkter Wechsel bei Vorhandensein
- Slide-Out bei keinem angrenzenden Monitor

#### Vertikale Bewegung (Oben/Unten)
- Nur möglich wenn kein Monitor in der Richtung
- Animation am Bildschirmrand

### 6. Fehlerbehandlung

- Definierte Error-Codes für alle Fehlerfälle
- Graceful degradation bei Monitor-Problemen
- Animation-Lock verhindert Überlappungen

## Erweiterbarkeit

Das System ist für folgende Erweiterungen vorbereitet:
- Zusätzliche Animations-Effekte
- Erweiterte Monitor-Konfigurationen
- Plugin-System für zusätzliche Features
