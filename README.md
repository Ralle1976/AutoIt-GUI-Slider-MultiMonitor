# GUI-Slider-MultiMonitor

Ein professionelles AutoIt-Tool für intelligente GUI-Navigation zwischen mehreren Monitoren.

![GUI-Slider in Aktion](docs/Ansicht1.jpg)
*GUI-Slider mit Windows 11 Style Visualizer in Aktion*

## 🚀 Features

- **4 Slider-Modi**: Standard, Classic, Direct, Continuous (empfohlen)
- **Multi-Monitor**: Unterstützt 1-12 Monitore in beliebiger Anordnung
- **Windows 11 Style Visualizer**: Real-time Monitor-Layout mit interaktiver Steuerung
- **Auto-Slide System**: Intelligente Maus-Erkennung mit konfigurierbaren Delays
- **Perfekte Navigation**: Direkte Pfade mit Ease-In-Out Animation
- **Hot-Plug**: Monitor an- oder abgesteckt, umsortiert oder in der Auflösung geändert – das Layout wird erkannt und der aktive Monitor neu zugeordnet
- **DPI-fest**: Per-Monitor-DPI-Awareness, damit Slide-Ziel und sichtbarer Rand auch bei gemischter Skalierung treffen; der Visualizer wächst mit der Anzeigeskalierung, ohne dass ein Text aus seiner Zeile läuft
- **Fenster wie der Monitor, auf dem sie stehen**: Hauptfenster und Konfigurationsdialog wachsen mit der Anzeigeskalierung des Monitors, auf dem sie gerade liegen - auf einem Monitor mit 200 % sind sie doppelt so gross wie auf einem mit 100 %, physisch aber genauso gross
- **Parken bleibt Parken**: Ein ausgefahrenes Fenster bleibt liegen, bis es wieder eingefahren wird – und kehrt dann an die Position vor dem Ausfahren zurück
- **Umfangreiches Logging**: Debug-Informationen für Troubleshooting

## 📦 Installation

1. **Download**: Repository klonen oder herunterladen
2. **Include**: Binden Sie die Wrapper-UDF in Ihr Projekt ein:
   ```autoit
   #include "SliderSystem.au3"
   ```
   Alternativ können Sie das eigenständige Hauptprogramm direkt über [src/main.au3](src/main.au3) starten.

   Die Datei am Repository-Root ist nur der Include-Pfad: sie bindet
   `src/modules/SliderSystem.au3` ein, die einzige Implementierung der
   `_SliderSystem_*`-API (dieselbe, mit der auch das Hauptprogramm arbeitet).
   Ein direkter Include einzelner Module ist möglich, erfordert aber
   `src/includes/GlobalVars.au3`, `src/includes/Constants.au3` und die
   benötigten Module in korrekter Reihenfolge.

## ⚡ Schnellstart

```autoit
#include <GUIConstantsEx.au3>
#include "SliderSystem.au3"

; Ihr GUI erstellen
Global $hGUI = GUICreate("Mein Programm", 400, 300)
Local $btnSlideLeft = GUICtrlCreateButton("← Links", 10, 10, 60, 30)
GUISetState(@SW_SHOW, $hGUI)

; Slider-System aktivieren
_SliderSystem_Init($hGUI)
_SliderSystem_SetMode($SLIDER_MODE_CONTINUOUS)
_SliderSystem_EnableAutoSlideIn(True)
AdlibRegister("_MyAutoSlide", 100)

; Event-Loop
While 1
    Local $msg = GUIGetMsg()

    Switch $msg
        Case $GUI_EVENT_CLOSE
            ExitLoop
        Case $btnSlideLeft
            _SliderSystem_SlideLeft()
    EndSwitch

    Sleep(10)
WEnd

; Cleanup
AdlibUnRegister("_MyAutoSlide")
_SliderSystem_Cleanup()

; Auto-Slide reagiert erst, wenn _CheckAutoSlide() regelmäßig aufgerufen wird
Func _MyAutoSlide()
    _CheckAutoSlide($hGUI)
EndFunc
```

Ein vollständiges OnEvent-Beispiel finden Sie in [examples/simple-example-onevent.au3](examples/simple-example-onevent.au3).

## 🎛️ Slider-Modi

Gewählt wird der Modus mit `_SliderSystem_SetMode($sMode)`:

| Modus | Konstante | Verhalten |
| --- | --- | --- |
| **Continuous** (empfohlen) | `$SLIDER_MODE_CONTINUOUS` | Intelligente Navigation zu entferntesten Monitoren, Verfahrwege mit Versatz-Berücksichtigung, Slide OUT am Zielmonitor in gewünschter Richtung - optimal für komplexe Setups |
| **Direct** | `$SLIDER_MODE_DIRECT` | Ignoriert Nachbar-Monitore, fährt sofort am aktuellen Monitor raus |
| **Classic** | `$SLIDER_MODE_CLASSIC` | Zwei-Klick-System: 1. Klick wechselt den Monitor, 2. Klick fährt aus |
| **Standard** | `$SLIDER_MODE_STANDARD` | Original-Verhalten: Monitor-Wechsel bei Nachbarn, sonst Slide OUT |

## 📋 Funktionsreferenz

### Initialisierung
- `_SliderSystem_Init($hGUI)` - Initialisiert das System für ein Host-GUI: Logging, DPI-Prüfung, Monitor-Erkennung und Startzustand; ist noch kein Log offen, wird `logs\gui-slider.log` neben dem Skript angelegt. `@error` 1 (kein Fensterhandle), 2 (Logging) oder 3 (keine Monitore). Lädt keine Konfiguration und meldet keinen Wechsel-Handler an – beides liegt beim Host
- `_SliderSystem_Cleanup()` - Räumt die Subsysteme ab, die die UDF gestartet hat (Auto-Slide, Visualizer, eigenes Logging); das Host-GUI bleibt unberührt

### Konfiguration
- `_SliderSystem_SetMode($sMode)` - Setzt den Slider-Modus (`$SLIDER_MODE_STANDARD`, `$SLIDER_MODE_CLASSIC`, `$SLIDER_MODE_DIRECT`, `$SLIDER_MODE_CONTINUOUS`). Ein unbekannter Name wird mit `@error` 2 zurückgewiesen und ändert nichts
- `_SliderSystem_EnableAutoSlideIn([$bEnable = True[, $iDelay = 250]])` - Auto-Slide aktivieren; reagiert erst, wenn `_CheckAutoSlide($hGUI)` regelmäßig aufgerufen wird (z. B. per `AdlibRegister`)
- `_SliderSystem_EnableVisualizer([$bEnable = True])` - Windows 11 Visualizer ein-/ausschalten; `@error` 2, wenn sich das Visualizer-Fenster nicht öffnen lässt
- `_SliderSystem_ShowConfig()` - Öffnet den Konfigurationsdialog (Status, Monitor-Setup, Visualizer-Schalter) mit eigener Message-Loop; kehrt zurück, sobald der Dialog geschlossen wird
- `_SliderSystem_UpdateVisualizer()` - Visualizer-Ansicht manuell aktualisieren; `False`, wenn der Visualizer aus ist

### Slide-Funktionen
- `_SliderSystem_SlideLeft()` - Slide nach links
- `_SliderSystem_SlideRight()` - Slide nach rechts
- `_SliderSystem_SlideUp()` - Slide nach oben
- `_SliderSystem_SlideDown()` - Slide nach unten
- `_SliderSystem_SlideIn()` - Fährt ein ausgefahrenes Fenster an die Position vor dem Ausfahren zurück. `@error` 2, wenn das Fenster nicht ausgefahren ist; scheitert die Fahrt selbst, meldet sie ihren Code (`$ERR_INVALID_MONITOR`, `$ERR_SLIDE_FAILED`)

Die vier Richtungen werten den aktiven Modus aus und liefern `True`, sobald die
Bewegung ausgeführt ist. `@error` 1 meldet ein nicht initialisiertes System,
`$ERR_ANIMATION_ACTIVE` eine noch laufende Animation – die Anfrage wird dann
verworfen und ändert nichts. Im Erfolgsfall ist `@error` 0.

### Info-Funktionen
- `_SliderSystem_GetCurrentMonitor()` - Aktuelle Monitor-Nummer
- `_SliderSystem_IsSlideOut()` - Prüft ob ausgefahren
- `_SliderSystem_GetSlidePosition()` - Aktuelle Position
- `_SliderSystem_GetMode()` - Aktueller Modus

### Display-Umgebung
- `_SliderSystem_RefreshMonitors()` - Prüft auf eine geänderte Monitor-Konfiguration
- `_InitDpiAwareness()` - Setzt die DPI-Awareness des Prozesses (optional für Hosts)

## 💡 Beispiele

### Mit Hotkeys
```autoit
; Hotkeys registrieren
HotKeySet("!{LEFT}", "_MySlideLeft")   ; Alt+Links
HotKeySet("!{RIGHT}", "_MySlideRight") ; Alt+Rechts

Func _MySlideLeft()
    _SliderSystem_SlideLeft()
EndFunc

Func _MySlideRight()
    _SliderSystem_SlideRight()
EndFunc
```

### Mit Status-Updates
```autoit
; Status-Label in Ihrem GUI
Local $lblStatus = GUICtrlCreateLabel("", 10, 250, 380, 20)

; In Event-Loop aktualisieren
Local $sStatus = "Monitor: " & _SliderSystem_GetCurrentMonitor() & " | "
$sStatus &= "Status: " & (_SliderSystem_IsSlideOut() ? "OUT" : "IN")
GUICtrlSetData($lblStatus, $sStatus)
```

## 🖥️ Multi-Monitor-Unterstützung

- **1-12 Monitore** unterstützt
- **Beliebige Anordnungen** (horizontal, vertikal, L-Form, etc.)
- **DPI-Skalierungs-Unterstützung** (100%, 125%, 150%, 175%, 200%)
- **Physisches Mapping** für korrekte Navigation
- **Hot-Plug Support** für Monitor-Änderungen

## 🖥️ DPI und gemischte Skalierung

Windows liefert je nach DPI-Awareness des Prozesses unterschiedliche
Koordinaten: `GetMonitorInfo` meldet physische Pixel, während `WinGetPos` und
`MouseGetPos` in einem DPI-unaware Prozess virtualisierte Werte liefern. Ein
Direktvergleich landet dann um genau den Skalierungsfaktor daneben – das
Slide-Ziel verfehlt und der sichtbare Rand ist nicht mehr treffbar.

Die Anwendung setzt deshalb vor der ersten Koordinate
`PER_MONITOR_AWARE_V2` (Fallback: `PER_MONITOR`, dann `SYSTEM`). Für die
eingebettete UDF gilt: die Awareness des Host-Prozesses wird **nicht**
umgestellt – das würde das Layout des Hosts verändern. Stattdessen meldet
`_SliderSystem_Init()` einen DPI-unaware Host, und die Monitor-Rechtecke
werden in den Koordinatenraum der Fenster-APIs umgerechnet.

Wer die UDF in einen eigenen DPI-unaware Host einbindet, kann die Awareness
vor der Initialisierung selbst setzen:

```autoit
#include "SliderSystem.au3"

_InitDpiAwareness()   ; optional: setzt PER_MONITOR_AWARE_V2
_SliderSystem_Init($hGUI)
```

Die Skalierung je Monitor liest das Programm unter Windows 8.1 und neuer mit
`GetDpiForMonitor`; fehlt die Schnittstelle, greift eine Heuristik über die
Auflösung. Im Visualizer steht die Skalierung nur in der Beschriftung - die
Rechtecke stehen im Verhältnis der Auflösungen, in der Anordnung von Windows.
Eine Grenze ist bekannt: In einem system-aware Prozess meldet die Schnittstelle
für jeden Monitor die System-DPI, die Beschriftung stimmt dort nur für Monitore
mit der System-Skalierung.

Der Visualizer selbst rechnet in einem festen Layout von 600 × 400 Einheiten.
Fenster, Bild und Schriften tragen die Anzeigeskalierung des primären Monitors,
eine Welt-Transformation hält das Zeichnen in den Einheiten des Layouts: Bei
200 % misst das Fenster 1200 × 800 Pixel, und die Texte passen in ihre Zeilen
wie bei 100 %. In Punkt angelegt hätte GDI+ sie über das DPI des Prozesses
verdoppelt - der Titel lief oben über, die Legende unten weg.

Die Fenster der App richten sich nach dem Monitor, auf dem sie stehen.
Hauptfenster und Konfigurationsdialog tragen ihre Maße in Einheiten von
100 % Anzeigeskalierung und wachsen mit der DPI des Monitors, auf dem sie
liegen (`_GetMonitorScale`). Ihre Schriften bekommen die Punkte des
Monitors: AutoIt rechnet eine Schrift in Punkt sonst mit dem Bildschirm des
Prozesses um, nicht mit dem Monitor des Fensters; auf dem Gate-Rechner
gemessen blieb eine Schrift in Punkt auf allen drei Monitoren gleich groß
(193×24 Pixel), auch auf dem mit der doppelten DPI.

Ein system-aware Prozess wird als Ganzes mit der System-Skalierung skaliert.
Dort behalten die Fenster die System-Skalierung, sonst passen ihre Texte
nicht mehr in ihre Controls. Die Fenster eines Hosts, der die UDF einbindet,
richtet die UDF nicht - sie sind sein Fenster.

### Monitor-Änderungen zur Laufzeit

Wird ein Monitor an- oder abgesteckt, verschoben oder in der Auflösung
geändert, erkennt das System die Änderung über `WM_DISPLAYCHANGE` und
zusätzlich über einen Abgleich der Layout-Signatur in der Hauptschleife.
Der aktive Monitor wird am identischen Rechteck wiedererkannt, sonst über
die Fensterposition, sonst über den primären Monitor. Liegt das Fenster
danach ausserhalb des sichtbaren Bereichs, wird es zurückgeholt – ein
ausgefahrenes Fenster bleibt aber liegen, solange sein sichtbarer Rand noch
auf einem Monitor liegt.

Für eigene Host-Anwendungen:

```autoit
; einmal pro Sekunde aufrufen
_SliderSystem_RefreshMonitors()
```

### Parken bleibt Parken

Ein ausgefahrenes Fenster ("geparkt") ragt bis auf einen schmalen sichtbaren
Rand aus dem Bild. Dieser Zustand bleibt bestehen, bis er ausdrücklich
beendet wird:

- **Einfahren kehrt zurück**: `_SliderSystem_SlideIn()` bringt das Fenster
  an die Position vor dem Ausfahren – auch wenn es zwischenzeitlich an einer
  anderen Kante noch einmal geparkt wurde oder an einer Monitor-Naht der
  "aktuelle Monitor" gewechselt ist.
- **Minimiert ist nicht verloren**: Ein minimiertes Fenster meldet die
  Position -32000/-32000; die verloren-Prüfung überspringt es.
- **Verschoben während des Parkens**: Steht das Fenster nicht mehr auf dem
  Parkziel, fährt es 50 px innerhalb der Kante ein.
- **Kein automatisches Einholen**: Die Wiederherstellung der Hauptschleife
  und die nach einem Monitor-Wechsel lassen ein geparktes Fenster liegen.
  Erst wenn der sichtbare Rand keinen Monitor mehr berührt (Monitor
  abgezogen), gilt es als verloren und wird zentriert.
- **Auf Wunsch zurückholen**: Hotkey bzw. Tray-Eintrag "GUI wiederherstellen"
  (im Hauptprogramm Alt+Ende) holt das Fenster auch im geparkten Zustand
  zurück und zentriert es.

Ein Host, der die UDF einbindet, holt ein geparktes Fenster mit
`_SliderSystem_SlideIn()` zurück.

## 📌 Tray-Menü der App

Das Hauptfenster der App hat keinen Schließen-Button - beendet wird sie über
das Tray-Menü:

| Eintrag | Wirkung |
| --- | --- |
| Anzeigen / Verstecken | Hauptfenster zeigen bzw. verstecken |
| Zentrieren | Hauptfenster auf seinem Monitor zentrieren |
| GUI wiederherstellen (Alt+Ende) | Ein geparktes oder verschwundenes Fenster zurückholen |
| Konfiguration öffnen | Die Konfigurationsdatei im Standard-Editor öffnen |
| Über... | Version, erkannte Monitore und Hotkeys zeigen |
| Beenden | Position speichern, wenn aktiviert, und die App beenden |

Die Einträge wirken über `Opt("TrayOnEventMode", 1)`. Bis Version 2.0 fehlte
dieser Modus: Kein Klick auf einen Tray-Eintrag erreichte das Programm, auch
"Beenden" nicht. Die Analyzer-Regel `TRAY001` meldet jetzt jedes Programm,
das Tray-Einträge anlegt, ohne den Modus zu setzen oder `TrayGetMsg()`
zu fragen.

## 🎨 Windows 11 Style Visualizer

- **Die Karte** zeigt die Monitore in der Anordnung von Windows - Lücken, Stapel und negative Koordinaten bleiben erhalten
- **Der Marker des Slider-Fensters** zeigt, wo das Fenster liegt: grün umrandet im Monitor, ausgefahren orange an der Parkkante, mit gelbem Streifen für den Rand, der sichtbar bleibt
- **Nummer, Auflösung und Skalierung** jedes Monitors: die Nummer groß in der Ecke ihres Rechtecks, das Übrige in der Legende darunter
- **Interaktive Steuerung**: Klick auf einen Monitor wechselt dorthin, die Maus hebt einen Monitor hervor
- **Info-Button** für die Daten, mit denen der Slider arbeitet
- **Stimmig bei jeder Anzeigeskalierung**: Fenster und Schriften wachsen mit dem Monitor
- **Zeichnet nur bei Änderung**: Solange sich Maus, Fenster und Monitor-Layout nicht ändern, kostet ein Update kein Zeichenwerk - in Ruhe liegt die kompilierte App bei 0 bis 0,3 % eines Kerns (vorher 5 bis 7 %)

Bilder des gezeichneten Panels liegen in [docs/screenshots/](docs/screenshots/), geschrieben vom Proof unter [tests/capture_proof.au3](tests/capture_proof.au3). Was der Visualizer zeichnet und warum, steht in [docs/WINDOWS11_VISUALIZER_IMPLEMENTATION.md](docs/WINDOWS11_VISUALIZER_IMPLEMENTATION.md).

## 📁 Datei-Struktur

```
AutoIt-GUI-Slider-MultiMonitor/
├── SliderSystem.au3                    # Include-Pfad der UDF (verweist auf src/modules/SliderSystem.au3)
├── examples/
│   └── simple-example-onevent.au3      # Vollständiges OnEvent-Beispiel
├── scripts/
│   ├── check_public_hygiene.py         # Zero-Leak Hygiene-Check (lokal und in CI)
│   ├── run_checks.py                   # Komplett-Gate (Windows + AutoIt)
│   ├── gate_job.ps1                    # Das Gate als Job: Komplett-Gate, Proof live, Smoke, neun Rot-Läufe
│   └── gate_lib.ps1                    # Die Funktionen des Job-Gates
├── src/
│   ├── main.au3                        # Haupteinstiegspunkt der Anwendung
│   ├── includes/
│   │   ├── Constants.au3               # System-Konstanten
│   │   └── GlobalVars.au3              # Globale Variablen
│   ├── modules/
│   │   ├── AutoSlideMode.au3           # Auto-Slide (Maus-Erkennung, Delays)
│   │   ├── DpiAwareness.au3            # Per-Monitor-DPI-Awareness
│   │   ├── MonitorChange.au3           # Runtime-Erkennung von Monitor-Änderungen
│   │   ├── ConfigManager.au3           # Konfigurationsverwaltung
│   │   ├── CloseRequest.au3            # Beenden, wenn ein anderes Programm um Schließen bittet (WM_CLOSE)
│   │   ├── GUIControl.au3              # Haupt-GUI, Events, Hotkeys, Slider-Modi
│   │   ├── Logging.au3                 # Logging-System mit Rotation
│   │   ├── MonitorDetection.au3        # Monitor-Erkennung, DEVMODE, Geometrie
│   │   ├── SlideGeometry.au3           # Parkziel, Einfahr-Position, verloren-Regel (reine Koordinaten)
│   │   ├── SliderLogic.au3             # Kern-Sliding-Logik und Animation
│   │   ├── SliderSystem.au3            # Die _SliderSystem_*-API (einzige Implementierung)
│   │   ├── WindowFont.au3              # Die Schriften der Fenster, mit der DPI ihres Monitors
│   │   ├── Visualization.au3           # Visualizer-Steuerung (Init/Update/Close)
│   │   ├── VisualizationLayout.au3     # Visualizer-Geometrie, DPI, Hit-Test
│   │   ├── VisualizationDraw.au3       # GDI+-Zeichenroutinen
│   │   ├── VisualizationFrame.au3      # Der Schlüssel eines Frames: zeichnen nur, wenn sich das Bild ändert
│   │   ├── MainWindow.au3              # Hauptfenster der App (fünf Buttons)
│   │   └── WindowPlacement.au3         # Fenster auf einem Monitor zentrieren
│   └── config/
│       └── settings.ini.example        # Beispiel-Konfiguration
├── docs/
│   ├── ARCHITECTURE.md                 # Architektur-Dokumentation
│   ├── SPEC_WALL.md                    # Meilenstein-Spezifikation und EGM-Audit
│   ├── ACCEPTANCE_TESTS.md             # Abnahmetests für die manuelle Prüfung
│   ├── PROJECT_STATUS_FINAL.md         # Finaler Projektstatus (Stand 1. Juni 2025)
│   ├── QUALITY_GATE.md                  # Die drei Gates, der Proof, der Smoke und die neun Rot-Läufe
│   ├── WINDOWS11_VISUALIZER_IMPLEMENTATION.md  # Was der Visualizer zeichnet und warum
│   ├── Ansicht1.jpg                    # Screenshot
│   ├── screenshots/                    # Vom Proof geschriebene Bilder des Visualizers
│   └── weitere Dokumentationen...
└── tests/
    ├── assert.au3                      # Test-Harness der AutoIt-Testskripte
    ├── probe_dpi_move.au3              # Misst, was ein Fenster auf einem Monitor mit anderer Skalierung tut
    ├── capture_proof.au3               # Visueller Proof: zehn Desk-Layouts, drei davon bei 200 % (render), oder der echte Desk (live)
    ├── proof_text.au3                  # Misst die Texte des Visualizers gegen ihre Zeilen
    ├── proof_pixels.au3                # Liest den Backbuffer des Visualizers Pixel für Pixel
    ├── proof_windows.au3               # Misst die Texte der Fenster der App gegen ihre Controls (live)
    ├── proof_repaint.au3               # Neuzeichnen auf Anforderung von Windows, im eigenen Prozess (live)
    ├── proof_frame.au3                 # In Ruhe zeichnet ein Update keinen Frame (live)
    ├── control_text.au3                # Textbreite in der Schrift eines echten Controls
    ├── exe_smoke.au3                   # Smoke der kompilierten App: Start, Parken per Klick, Ruhe, Schließen von außen
    ├── smoke_tools.au3                 # Helfer des Smokes: Prozesse, Fenster, Klicks, Schließwünsche
    ├── smoke_capture.au3               # Schreibt die Fenster der App als PNG (PrintWindow)
    ├── smoke_click.au3                 # Klicks des Smokes auf den eigenen Button der App
    ├── smoke_main.au3                  # Liest die fünf Buttons im Bild des Hauptfensters
    ├── run_checks.py                   # Führt alle Offline-Checks aus
    ├── debug_monitors.au3              # Monitor-Debug-Tool
    ├── test_auto_slide.au3             # Auto-Slide-Test (öffnet Test-GUI)
    ├── test_dpi_scaling.au3            # Monitor-DPI und Geometrie des Visualizers
    ├── test_monitor_debug.au3          # Monitor-Details (öffnet Dialoge)
    ├── test_monitor_detection.au3      # Monitor-Tests
    ├── test_slide_geometry.au3         # Park-/Einfahr-Geometrie mit eingespeisten Monitor-Layouts
    ├── test_slide_lifecycle.au3        # Parken und Einfahren mit einem echten Fenster
    ├── test_slider_facade.au3          # Die öffentliche _SliderSystem_*-API
    ├── test_visual_helpers.au3         # Reine Helfer des Visualizer-Layouts (Legende, Marker)
    ├── test_visual_layout.au3          # Das gezeichnete Layout: Lücken und Stapel bleiben erhalten
    └── tools/                          # Parser, Regeln und Referenzmodelle, ihre Tests (siehe docs/QUALITY_GATE.md)
```

## ✅ Status: PRODUCTION READY

**Version**: 2.1  
**Empfohlener Modus**: Continuous  
**Getestet mit**: Windows 10/11, Multi-Monitor-Setups  
**Performance** (kompilierte App, auf dem Gate-Rechner mit drei Monitoren gemessen): in Ruhe 0 bis 0,3 % eines Kerns - Prozessortime über zehn Sekunden; bewegte sich der Cursor der Maschine unterdessen über den Schreibtisch, maß der Smoke 0,5 bis 2,5 %. Ein Cursor, der die Karte des Visualizers kreuzt, lässt ihn neu zeichnen: 100 Kreuzungen in zehn Sekunden kosteten 2 bis 4,3 % eines Kerns. Vor dem Frame-Schlüssel zeichnete der Visualizer bei jedem Update: 5 bis 7 %. Ein Frame des Visualizers: 8 bis 20 ms bei Faktor 1, 17 bis 18 ms bei Faktor 2. Gemessen vom Smoke der kompilierten App und vom Proof ([docs/QUALITY_GATE.md](docs/QUALITY_GATE.md))

## 🧪 Testen & Build

### Offline-Checks (ohne AutoIt, deterministisch)

Voraussetzung: Python 3.10+ — sonst nichts. Kein Netzwerk, kein Windows nötig.

```bash
python tests/run_checks.py
```

AutoIt läuft nur unter Windows. Die Fehlerklassen, die dieses Projekt wirklich
getroffen hat - negative Monitor-Koordinaten, Off-by-one in der Clamp-Logik,
nicht freigegebene GDI+-Handles, fehlendes UTF-8-BOM -, sind rein geometrisch
oder strukturell; die Suite prüft sie deterministisch und ohne Hardware.

### Komplett-Gate (Windows + AutoIt)

Mit installierter AutoIt-Toolchain läuft zusätzlich das Komplett-Gate mit einem Befehl:

```bash
python scripts/run_checks.py
```

Es prüft nacheinander:

1. **Hygiene** - `scripts/check_public_hygiene.py` ohne Fundstellen
2. **Offline-Checks** - die deterministische Suite aus `tests/run_checks.py`
3. **Syntax** - Au3Check im Strict-Modus über alle `.au3`-Dateien
4. **Build** - `src/main.au3` wird mit Aut2Exe für x86 und x64 kompiliert (ohne UPX)
5. **Tests** - die elf Skripte unter `tests/` (Liste in [docs/QUALITY_GATE.md](docs/QUALITY_GATE.md)); dabei geöffnete Fenster werden automatisch geschlossen

Bei Erfolg endet der Lauf mit `Gate PASSED: 5/5 check(s) passed.` Fehlt AutoIt, zählen Au3Check,
Build und Tests als fehlgeschlagen. Liegt AutoIt nicht im Standardinstallationspfad, wird das
Verzeichnis per `--autoit-dir` oder über die Umgebungsvariable `AUTOIT_DIR` angegeben. Die
Logdateien der Tests landen in `logs/` und `tests/logs/` (gitignored). Verifiziert mit AutoIt
3.3.16.1 und 3.3.18.0 unter Windows 11.

Einzelne Tests starten Sie direkt, z. B. `tests\test_monitor_detection.au3`. Die ausführbare
Datei erstellen Sie mit:

```bash
Aut2exe.exe /in src\main.au3 /out GUI-Slider.exe /nopack
```

| Check | Prüft |
| --- | --- |
| `tests/tools/au3_static_analyzer.py` | UTF-8-BOM-Pflicht, Include-Auflösung, `#include-once`, Block-Balance, doppelte/undefinierte Funktionen, nicht deklarierte Variablen, DllCall-Out-Parameter, GDI+-Dispose-Bilanz, Secret-/PII-Muster, Build-Artefakte, Tray-Einträge ohne Event-Modus |
| `tests/tools/test_geometry.py` | DEVMODEW-Layout (220 Bytes, Offset 76, signierte `dmPosition`), Slide-Out-Geometrie |
| `tests/tools/test_geometry_model.py` | Hit-Test, Nachbar-Erkennung, virtuelle Desktop-Grenzen, Monitor-Reihenfolge, Clamping — auch für Layouts mit negativen X/Y-Koordinaten |
| `tests/tools/test_display_env.py` | Referenzmodell zu DPI-Awareness und Layout-Wechseln: Layout-Signatur, Neuzuordnung des aktiven Monitors, Koordinatenraum eines DPI-unaware Prozesses, gemeldete DPI und Zeichnungsfaktor je Awareness |
| `tests/tools/test_source_guards.py` | Quell-Guards: Die AutoIt-Quellen halten die Regeln, auf die das Modell baut (Monitor-Index-Bounds, DPI aus dem `DllCall`-Ergebnis, Zeichnungsfaktor des Visualizers, sichtbarer Rand) |
| `tests/tools/test_analyzer_rules.py` | Selbsttests der Analyzer-Regeln: Jede Regel meldet eine synthetische Verletzung, korrekten Code nicht |
| `tests/tools/test_slide_lifecycle.py` | Parkziel, Einfahr-Position und verloren-Regel im Referenzmodell – auch für L-förmige und gestufte Desktops und Fenster über einer Monitor-Naht |
| `tests/tools/test_facade_guards.py` | Selbsttests der Guards für Parken/Einfahren und die öffentliche API (eine Implementierung, README-Abgleich in beide Richtungen) |
| `tests/tools/test_visual_layout_model.py` | Referenzmodell des Visualizer-Layouts: ein gemeinsamer Faktor für alle Monitore, die echte Anordnung des Desktops, Hit-Test in Lücken, Marker des Fensters |
| `tests/tools/test_visualizer_guards.py` | Quell-Guards des Visualizers: ein Layout für Zeichnen und Hit-Test, die echte Anordnung des Desktops, DPI nur als Beschriftung, Schriften in Pixeln, Fenster und Zeichnung im selben Maß, Marker innerhalb seines Monitors, Nummer weicht dem Marker |
| `tests/tools/test_tray_guard.py` | Selbsttests der Tray-Regel `TRAY001`: Tray-Einträge ohne OnEvent-Modus und ohne `TrayGetMsg()` werden gemeldet; die App und ihr Beispiel setzen den Modus, "Beenden" beendet wie das Schließen des Fensters |
| `AU3Check` | Erster Schritt der Offline-Suite, nur wenn AutoIt installiert ist; fehlt es, wird der Schritt übersprungen. Im Komplett-Gate ist Au3Check Pflicht |
| `tests/tools/test_file_rules.py` | Selbsttests der Datei-Regeln `SYM004` und `VAR002`: Was Au3Check sieht, wenn es eine Datei allein prüft - eine Funktion aus einem nicht eingebundenen Modul, ein Global hinter seiner Verwendung |
| `tests/tools/test_frame_rule.py` | Selbsttests der Frame-Regeln `FRAME001` und `FRAME002`: Der Schlüssel eines Frames nennt jeden Eingang des Zeichnens |

Exit-Code 0 = alle Checks grün.

Die Suite läuft in CI bei jedem Pull Request und bei Pushes auf `main`
(Workflow `Offline Checks`); der Zero-Leak-Check läuft separat im Workflow
`Public Hygiene Gate`.

### Testskripte unter `tests/`

Alle elf Skripte laufen im Komplett-Gate und enden von selbst; die beiden, die
Fenster oder Dialoge offen lassen (`test_auto_slide.au3`,
`test_monitor_debug.au3`), bekommt das Gate nach drei bzw. einer Sekunde zu. Ein
Skript direkt starten:

```bash
tests\test_monitor_detection.au3   # Monitor-Erkennung auf echter Hardware
tests\test_slide_lifecycle.au3     # Parken und Einfahren mit einem echten Fenster
```

`test_slide_geometry.au3` schreibt die Monitor-Layouts direkt in `$g_aMonitors`
und braucht keinen Desktop, `test_dpi_scaling.au3` öffnet kein Fenster. Die
Tests mit einem echten Fenster brauchen eine interaktive Sitzung; was die
Sitzung nicht kann (minimieren, eine Monitor-Naht), melden sie mit `[SKIP]`.
Welches Skript was prüft, steht in [docs/QUALITY_GATE.md](docs/QUALITY_GATE.md).

### Visueller Proof des Visualizers

```bash
tests\capture_proof.au3          # zehn Desk-Layouts aus Synthetic-Daten, drei davon noch einmal bei 200 %
tests\capture_proof.au3 live     # der echte Desk, das Fenster gefahren über die öffentliche API
```

Beide Läufe lesen den Backbuffer des Visualizers Pixel für Pixel - die Farbe
jedes Monitors, der Marker des Fensters, Lücken und Naht -, messen die Texte
mit den Schriften des Visualizers gegen ihre Zeilen und schreiben die Bilder
nach `tests/output/proof/`. Der `render`-Lauf gehört zum Komplett-Gate und
liefert auf jedem Rechner dieselben Bilder. Ein Lauf, in dem eine Prüfung
nicht stimmt, endet mit Exit-Code 1 und einer `[FAIL]`-Zeile.

Der `live`-Lauf misst zusätzlich die Fenster der App - die Texte des
Konfigurationsdialogs und des Hauptfensters -, das Neuzeichnen auf Anforderung
von Windows, nach einem Frame und mitten in einem, und die Ruhe: 20 Updates, die
nichts ändern, zeichnen keinen Frame. Er gehört nicht zum Komplett-Gate, sondern
zum Gate als Job.

### Das Gate als Job

`powershell -ExecutionPolicy Bypass -File scripts\gate_job.ps1 -Branch <branch>`
läuft auf einem frischen Klon des Branches: das Komplett-Gate, der Proof auch
`live` auf dem echten Desk, der Smoke der kompilierten App (x64 und x86) und
neun absichtlich eingebaute Fehler, von denen jeder die Prüfung finden muss, die
dafür zuständig ist. Die Bilder des Laufs werden nur bei strengem Grün auf
denselben Branch gepusht. Der Lauf endet immer mit Exit-Code 0 und einer
`FINAL:`-Zeile - ob er bestanden hat, sagt nur diese Zeile. Ablauf, Bedingungen
und die neun Rot-Läufe: [docs/QUALITY_GATE.md](docs/QUALITY_GATE.md).

## 🤝 Beitragen

1. Fork das Repository
2. Erstelle einen Feature-Branch
3. Committe deine Änderungen
4. Erstelle einen Pull Request

Vor dem Pull Request muss der Test- & Build-Gate grün sein, Details in [CONTRIBUTING.md](CONTRIBUTING.md).

## 📄 Lizenz

MIT License - siehe [LICENSE](LICENSE) Datei für Details.

## 👤 Autor

**Ralle1976** - [GitHub](https://github.com/Ralle1976)

## 🔗 Links

- [GitHub Repository](https://github.com/Ralle1976/AutoIt-GUI-Slider-MultiMonitor)
- [AutoIt Community](https://www.autoitscript.com/forum/)