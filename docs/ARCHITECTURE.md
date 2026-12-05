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
  - `_SlideWindow()`: Haupt-Slider-Funktion
  - `_DetermineSlideDirection()`: Automatische Richtungsbestimmung
  - `_MoveToNextMonitor()`: Monitor-Wechsel
  - `_CenterOnMonitor()`: GUI zentrieren

#### AutoSlideMode.au3
- **Zweck**: Automatisches Ein-/Ausfahren abhängig von der Mausposition
- **Hauptfunktionen**:
  - `_SetAutoSlideMode()`: Auto-Slide aktivieren/deaktivieren
  - `_CheckAutoSlide()`: Zyklische Prüfung (Maus über GUI/Rand?)
  - `_IsMouseOverVisibleEdge()`: Erkennung des sichtbaren Randes

#### Visualisierung (3 Module)
Die Visualisierung ist bewusst getrennt, damit Geometrie, Zeichnen und
Lebenszyklus unabhängig testbar bleiben:

- **VisualizationLayout.au3** – Geometrie
  - `_CalculateScale()`, `_CalculateMonitorScaling()`: Skalierung/DPI
  - `_BuildVisualLayout()`: EIN Layout für Zeichnen **und** Hit-Test
  - `_GetMonitorAtVisualizerPoint()`: Klick-Zuordnung
  - `_GetMonitorHandle()`: HMONITOR für `GetDpiForMonitor`
- **VisualizationDraw.au3** – GDI+
  - `_DrawVisualization()`, `_DrawMonitors()`, `_DrawGUIWindow()`
  - `_GetFontFamily()` / `_ReleaseFontFamily()`: Font-Familie wird genau
    einmal erzeugt und einmal freigegeben (kein Handle-Leak pro Frame)
- **Visualization.au3** – Steuerung
  - `_InitVisualization()`, `_UpdateVisualization()`, `_CloseVisualization()`
  - Fensternachrichten (`WM_LBUTTONDOWN`, `WM_MOUSEMOVE`, `WM_MOUSELEAVE`)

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
```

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
