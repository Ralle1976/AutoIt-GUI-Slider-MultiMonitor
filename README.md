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
- **DPI-fest**: Per-Monitor-DPI-Awareness, damit Slide-Ziel und sichtbarer Rand auch bei gemischter Skalierung treffen
- **Umfangreiches Logging**: Debug-Informationen für Troubleshooting

## 📦 Installation

1. **Download**: Repository klonen oder herunterladen
2. **Include**: Binden Sie die Wrapper-UDF in Ihr Projekt ein:
   ```autoit
   #include "SliderSystem.au3"
   ```
   Alternativ können Sie das eigenständige Hauptprogramm direkt über [src/main.au3](src/main.au3) starten.

   Die Wrapper-UDF lädt alle Module aus `src/` und stellt die öffentliche
   `_SliderSystem_*`-API bereit. Ein direkter Include einzelner Module ist
   möglich, erfordert aber `src/includes/GlobalVars.au3`,
   `src/includes/Constants.au3` und die benötigten Module in korrekter
   Reihenfolge.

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

### **Continuous Mode** (EMPFOHLEN) ⭐
```autoit
_SliderSystem_SetMode($SLIDER_MODE_CONTINUOUS)
```
- Intelligente Navigation zu entferntesten Monitoren
- Perfekte Verfahrwege mit Versatz-Berücksichtigung
- Slide OUT am Zielmonitor in gewünschter Richtung
- Optimal für komplexe Multi-Monitor-Setups

### **Direct Mode**
```autoit
_SliderSystem_SetMode($SLIDER_MODE_DIRECT)
```
- Ignoriert Nachbar-Monitore
- Fährt sofort am aktuellen Monitor raus

### **Classic Mode**
```autoit
_SliderSystem_SetMode($SLIDER_MODE_CLASSIC)
```
- Zwei-Klick-System
- 1. Klick = Monitor wechseln, 2. Klick = Slide OUT

### **Standard Mode**
```autoit
_SliderSystem_SetMode($SLIDER_MODE_STANDARD)
```
- Original-Verhalten
- Monitor-Wechsel bei Nachbarn, sonst Slide OUT

## 📋 Funktionsreferenz

### Initialisierung
- `_SliderSystem_Init($hGUI)` - Initialisiert das System für ein GUI
- `_SliderSystem_Cleanup()` - Bereinigt das System

### Konfiguration
- `_SliderSystem_SetMode($sMode)` - Setzt den Slider-Modus (`$SLIDER_MODE_STANDARD`, `$SLIDER_MODE_CLASSIC`, `$SLIDER_MODE_DIRECT`, `$SLIDER_MODE_CONTINUOUS`)
- `_SliderSystem_EnableAutoSlideIn([$bEnable = True[, $iDelay = 250]])` - Auto-Slide aktivieren; reagiert erst, wenn `_CheckAutoSlide($hGUI)` regelmäßig aufgerufen wird (z. B. per `AdlibRegister`)
- `_SliderSystem_EnableVisualizer([$bEnable = True])` - Windows 11 Visualizer ein-/ausschalten
- `_SliderSystem_ShowConfig()` - Konfigurationsdatei öffnen (derselbe Weg wie im Tray-Menü)
- `_SliderSystem_UpdateVisualizer()` - Visualizer-Ansicht manuell aktualisieren

### Slide-Funktionen
- `_SliderSystem_SlideLeft()` - Slide nach links
- `_SliderSystem_SlideRight()` - Slide nach rechts
- `_SliderSystem_SlideUp()` - Slide nach oben
- `_SliderSystem_SlideDown()` - Slide nach unten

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

### Monitor-Änderungen zur Laufzeit

Wird ein Monitor an- oder abgesteckt, verschoben oder in der Auflösung
geändert, erkennt das System die Änderung über `WM_DISPLAYCHANGE` und
zusätzlich über einen Abgleich der Layout-Signatur in der Hauptschleife.
Der aktive Monitor wird am identischen Rechteck wiedererkannt, sonst über
die Fensterposition, sonst über den primären Monitor. Liegt das Fenster
danach ausserhalb des sichtbaren Bereichs, wird es zurückgeholt.

Für eigene Host-Anwendungen:

```autoit
; einmal pro Sekunde aufrufen
_SliderSystem_RefreshMonitors()
```

## 🎨 Windows 11 Style Visualizer

- **Real-time Monitor-Darstellung** mit korrekten Positionen
- **GUI-Status-Visualisierung** (Orange=ausgefahren, Grün=eingefahren)
- **Interaktive Steuerung** (Klick auf Monitor wechselt dorthin)
- **Info-Button** für System-Informationen
- **Sichtbare Bereiche** (8-Pixel Edge-Detection)

## 📁 Datei-Struktur

```
AutoIt-GUI-Slider-MultiMonitor/
├── SliderSystem.au3                    # Öffentliche Wrapper-UDF (_SliderSystem_*)
├── examples/
│   └── simple-example-onevent.au3      # Vollständiges OnEvent-Beispiel
├── scripts/
│   ├── check_public_hygiene.py         # Zero-Leak Hygiene-Check (lokal und in CI)
│   └── run_checks.py                   # Test- & Build-Gate (Windows + AutoIt)
├── src/
│   ├── main.au3                        # Haupteinstiegspunkt der Anwendung
│   ├── includes/
│   │   ├── Constants.au3               # System-Konstanten
│   │   ├── GlobalVars.au3              # Globale Variablen
│   │   └── Settings.au3                # Einstellungsverwaltung (INI)
│   ├── modules/
│   │   ├── AutoSlideMode.au3           # Auto-Slide (Maus-Erkennung, Delays)
│   │   ├── DpiAwareness.au3            # Per-Monitor-DPI-Awareness
│   │   ├── MonitorChange.au3           # Runtime-Erkennung von Monitor-Änderungen
│   │   ├── ConfigManager.au3           # Konfigurationsverwaltung
│   │   ├── GUIControl.au3              # Haupt-GUI, Events, Hotkeys, Slider-Modi
│   │   ├── Logging.au3                 # Logging-System mit Rotation
│   │   ├── MonitorDetection.au3        # Monitor-Erkennung, DEVMODE, Geometrie
│   │   ├── SliderLogic.au3             # Kern-Sliding-Logik und Animation
│   │   ├── SliderSystem.au3            # _SliderSystem_*-Einbinde-API (diese Referenz)
│   │   ├── Visualization.au3           # Visualizer-Steuerung (Init/Update/Close)
│   │   ├── VisualizationLayout.au3     # Visualizer-Geometrie, DPI, Hit-Test
│   │   └── VisualizationDraw.au3       # GDI+-Zeichenroutinen
│   └── config/
│       └── settings.ini.example        # Beispiel-Konfiguration
├── examples/
│   └── simple-example-onevent.au3      # Vollständiges Beispiel (OnEvent-Modus)
├── docs/
│   ├── PROJECT_STATUS_FINAL.md         # Finaler Projektstatus
│   ├── ARCHITECTURE.md                 # Architektur-Dokumentation
│   ├── Ansicht1.jpg                    # Screenshot
│   └── weitere Dokumentationen...
└── tests/
    ├── run_checks.py                   # Führt alle Offline-Checks aus
    ├── tools/
    │   ├── au3_parser.py               # AutoIt-Parser (Includes, Funktionen)
    │   ├── au3_rules.py                # Regeln des statischen Analyzers
    │   ├── au3_static_analyzer.py      # CLI des statischen Analyzers
    │   ├── geometry_model.py           # Referenzmodell der Koordinaten-Mathematik
    │   ├── test_geometry.py            # DEVMODE-/Slide-Geometrie-Tests
    │   ├── test_geometry_model.py      # Tests des Referenzmodells
    │   └── test_source_guards.py       # Source-Guards + Analyzer-Selbsttests
    ├── debug_monitors.au3              # Monitor-Debug-Tool
    ├── test_auto_slide.au3             # Auto-Slide-Test (öffnet Test-GUI)
    ├── test_monitor_debug.au3          # Monitor-Details (öffnet Dialoge)
    └── test_monitor_detection.au3      # Monitor-Tests
```

## ✅ Status: PRODUCTION READY

**Version**: 2.0 Final  
**Empfohlener Modus**: Continuous  
**Getestet mit**: Windows 10/11, Multi-Monitor-Setups  
**Performance**: < 1% CPU, ~15MB RAM

## 🧪 Testen & Build

### Offline-Checks (ohne AutoIt, deterministisch)

Voraussetzung: Python 3.10+ — sonst nichts. Kein Netzwerk, kein Windows nötig.

```bash
python tests/run_checks.py
```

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
5. **Tests** - alle Skripte unter `tests/`; dabei geöffnete Fenster werden automatisch geschlossen

Bei Erfolg endet der Lauf mit `Gate PASSED: 5/5 check(s) passed.` Liegt AutoIt nicht im
Standardinstallationspfad, wird das Verzeichnis per `--autoit-dir` oder über die
Umgebungsvariable `AUTOIT_DIR` angegeben. Die Logdateien der Tests landen in `logs/` und
`tests/logs/` (gitignored). Verifiziert mit AutoIt 3.3.16.1 und 3.3.18.0 unter Windows 11.

Einzelne Tests starten Sie direkt, z. B. `tests\test_monitor_detection.au3`. Die ausführbare
Datei erstellen Sie mit:

```bash
Aut2exe.exe /in src\main.au3 /out GUI-Slider.exe /nopack
```

| Check | Prüft |
| --- | --- |
| `tests/tools/au3_static_analyzer.py` | UTF-8-BOM-Pflicht, Include-Auflösung, `#include-once`, Block-Balance, doppelte/undefinierte Funktionen, nicht deklarierte Variablen, DllCall-Out-Parameter, GDI+-Dispose-Bilanz, Secret-/PII-Muster, Build-Artefakte |
| `tests/tools/test_geometry.py` | DEVMODEW-Layout (220 Bytes, Offset 76, signierte `dmPosition`), Slide-Out-Geometrie |
| `tests/tools/test_geometry_model.py` | Hit-Test, Nachbar-Erkennung, virtuelle Desktop-Grenzen, Monitor-Reihenfolge, Clamping — auch für Layouts mit negativen X/Y-Koordinaten |
| `tests/tools/test_source_guards.py` | Quell-Guards (Monitor-Index-Bounds, DPI-Out-Parameter, sichtbarer Rand) und Selbsttests der Analyzer-Regeln |
| `AU3Check` | Nur wenn AutoIt installiert ist; wird sonst automatisch übersprungen |

Exit-Code 0 = alle Checks grün.

Die Suite läuft in CI bei jedem Pull Request und bei Pushes auf `main`
(Workflow `Offline Checks`); der Zero-Leak-Check läuft separat im Workflow
`Public Hygiene Gate`.

### Interaktive Tests (Windows + AutoIt)

```bash
tests\test_monitor_detection.au3   # Monitor-Erkennung auf echter Hardware
tests\test_monitor_debug.au3       # Vergleich der Erkennungsmethoden
tests\test_auto_slide.au3          # Auto-Slide-Verhalten
```

### Warum Offline-Tests?

AutoIt ruft WinAPI auf und ist ohne Windows nicht ausführbar. Die kritischen
Fehlerklassen dieses Projekts sind aber rein geometrisch bzw. strukturell:
negative Monitor-Koordinaten, Off-by-one in der Clamp-Logik, nicht
freigegebene GDI+-Handles, fehlendes UTF-8-BOM. Genau diese prüft die Suite
deterministisch und ohne Hardware.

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