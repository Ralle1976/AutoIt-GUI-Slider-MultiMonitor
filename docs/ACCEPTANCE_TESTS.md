# Abnahmetests

Manuelle Prüfung des Meilensteins **Public-main Go** gegen die
[SPEC_WALL.md](SPEC_WALL.md). Jeder Test nennt Vorbedingung, Schritte,
Erwartung und die automatische Absicherung, die denselben Sachverhalt
abdeckt.

## Vorbereitung

- `src\main.au3` starten (AutoIt 3.3.16.1 oder neuer) oder `GUI-Slider.exe`
  bauen: `Aut2exe.exe /in src\main.au3 /out GUI-Slider.exe /nopack`
- Tastenkürzel im Standard (eigene `settings.ini` kann abweichen):
  Alt+Pfeil fahren in die Richtung, Alt+Leertaste schaltet ein/aus um,
  Alt+Pos1 zentriert, Alt+Ende holt das Fenster zurück.
- Logdatei: `logs\gui-slider.log` neben dem gestarteten Skript.
- "Freie Kante" bedeutet: In dieser Richtung liegt kein weiterer Monitor.
- Für A6 zwei Monitore, der zweite rechts vom primären.
- Für A10 mindestens ein Monitor mit anderer Skalierung als 100 %.

## A1 - Parken bleibt liegen

- Schritte: Fenster mit Alt+Pfeil an eine freie Kante fahren, 10 Sekunden
  warten.
- Erwartung: Das Fenster bleibt mit sichtbarem Rand liegen. Das Log enthält
  in der Zeit keine Zeile "GUI ist außerhalb des sichtbaren Bereichs".
- Automatisierung: `tests\test_slide_lifecycle.au3` (main loop),
  `tests\test_slide_geometry.au3` (lost rule).

## A2 - Einfahren kehrt zur Herkunftsposition zurück

- Schritte: Fenster an eine markante Position ziehen. Mit Alt+Pfeil an eine
  freie Kante fahren, mit Alt+Leertaste wieder einfahren.
- Erwartung: Das Fenster steht wieder an der Ausgangsposition (Abweichung
  höchstens 1 px).
- Variante Modus Continuous: Alt+Pfeil fährt zum äußersten Monitor und dort
  heraus; Alt+Leertaste bringt das Fenster an die Position auf dem Zielmonitor
  zurück.
- Automatisierung: `tests\test_slide_lifecycle.au3` (slide out / slide in),
  `tests\test_slider_facade.au3` (slide in from ...).

## A3 - Erneut parken von einer anderen Kante

- Schritte: Fenster nach rechts parken (Alt+Pfeil nach rechts), dann nach
  unten parken (Alt+Pfeil nach unten). Erneut Alt+Pfeil nach unten.
- Erwartung: Beim zweiten Parken ist nur die Ecke sichtbar. Das Einfahren
  bringt das Fenster an die Position vor dem **ersten** Ausfahren zurück.
- Automatisierung: `tests\test_slide_geometry.au3` (park again).

## A4 - Auto-Slide ohne Endlosschleife

- Vorbedingung: Auto-Slide in der Konfiguration eingeschaltet
  (`AutoSlideMode=1`).
- Schritte: Fenster mit Alt+Pfeil an eine freie Kante fahren, Maus vom
  Fenster weglegen und 10 Sekunden nicht bewegen. Dann den Mauszeiger auf
  den sichtbaren Rand führen, anschließend vom Fenster weglegen.
- Erwartung: Ohne Mausbewegung bleibt das Fenster geparkt. Über dem
  sichtbaren Rand fährt es ein; legt man die Maus vom Fenster weg, fährt es
  nach der Verzögerung wieder aus. Es gibt kein dauerhaftes Ein- und
  Ausfahren.
- Automatisierung: `tests\test_slide_lifecycle.au3` (main loop) deckt die
  verloren-Prüfung ab; das Verhalten der Maus ist manuell zu prüfen.

## A5 - Während des Parkens verschoben

- Schritte: Fenster parken. Das Fenster am sichtbaren Rand greifen und
  um einige Zentimeter verschieben. Dann Alt+Leertaste.
- Erwartung: Das Fenster fährt ein und steht 50 px innerhalb der Kante, an
  der es geparkt war.
- Automatisierung: `tests\test_slide_lifecycle.au3` (moved while parked).

## A6 - Monitor abziehen

**Fall 1 - Fenster hängt am abgezogenen Monitor**

- Schritte: Fenster am rechten (äußeren) Rand des zweiten Monitors parken.
  Zweiten Monitor abziehen.
- Erwartung: Das Fenster kommt von selbst zurück und ist auf dem primären
  Monitor zentriert.

**Fall 2 - Fenster parkt an der gemeinsamen Kante**

- Schritte: Fenster am rechten Rand des primären Monitors parken. Zweiten
  Monitor abziehen.
- Erwartung: Das Fenster bleibt geparkt. Alt+Leertaste fährt es an seine
  Ausgangsposition ein.
- Automatisierung für beide Fälle: `tests\test_slide_geometry.au3`
  (monitor removed), `tests\test_slide_lifecycle.au3` (layout refresh).

## A7 - Minimieren und Wiederherstellen

- Schritte: Fenster normal anzeigen, über die Taskleiste minimieren,
  5 Sekunden warten, wiederherstellen. Dann mit geparktem Fenster
  wiederholen.
- Erwartung: Das Log enthält keine Zeile "GUI ist außerhalb des
  sichtbaren Bereichs". Nach dem Wiederherstellen steht das Fenster an
  derselben Position wie zuvor; ein geparktes Fenster lässt sich weiterhin
  einfahren.
- Automatisierung: `tests\test_slide_lifecycle.au3` (minimized window).

## A8 - Rückholen auf Wunsch

- Schritte: Fenster parken. Alt+Ende drücken. Wiederholen mit dem
  Tray-Eintrag "GUI wiederherstellen".
- Erwartung: Das Fenster wird zentriert und gilt als eingefahren; der
  nächste Alt+Leertaste fährt es wieder heraus.
- Automatisierung: `tests\test_slide_lifecycle.au3` (recover).

## A9 - UDF nach dem Schnellstart der README

- Schritte: Das Schnellstart-Beispiel aus der README als eigenes Skript
  neben `SliderSystem.au3` speichern und starten.
- Erwartung: Das Programm startet ohne Fehlermeldung. In dieser Reihenfolge
  gilt:
  - `_SliderSystem_Init($hGUI)` liefert `True`, `@error` 0.
  - `_SliderSystem_SetMode("Nonsense")` liefert `False` mit `@error` 2;
    `_SliderSystem_GetMode()` liefert weiterhin den vorigen Modus.
  - `_SliderSystem_SlideIn()` auf einem nicht geparkten Fenster liefert
    `False` mit `@error` 2.
  - Nach `_SliderSystem_Cleanup()` liefern `_SliderSystem_SlideLeft()` und
    `_SliderSystem_SlideIn()` `False` mit `@error` 1.
  - Die UDF legt ihre Logdatei unter `logs\` neben dem Skript an und schließt
    sie mit `_SliderSystem_Cleanup()`.
- Automatisierung: `tests\test_slider_facade.au3`.

## A10 - Konfigurationsdialog der UDF

- Schritte: `_SliderSystem_ShowConfig()` aufrufen. Monitor, Status,
  Position, Modus und die Liste der Monitore prüfen. "Visualizer Ein/Aus"
  einmal drücken und die Beschriftung jedes Monitors im Visualizer mit der
  Einstellung in Windows vergleichen. Noch einmal drücken, dann
  "Schliessen".
- Erwartung: Der Dialog zeigt die Monitor-Nummern unverändert gegenüber dem
  Zustand vor dem Öffnen. Der Visualizer öffnet und schließt sich. Der
  Aufruf kehrt mit `True` zurück. Die Beschriftung jedes Monitors nennt die
  in Windows eingestellte Skalierung. Kein Monitor ist allein wegen seiner
  Skalierung größer gezeichnet.
- Automatisierung: `tests\test_slider_facade.au3` (config dialog); die
  Skalierung und die Geometrie des Visualizers prüft
  `tests\test_dpi_scaling.au3`.

## A11 - Gates

- Erwartung: `python tests/run_checks.py` endet mit "All checks passed",
  `python scripts/check_public_hygiene.py` mit 0 Fundstellen,
  `python scripts/run_checks.py` (Windows mit AutoIt) mit
  `Gate PASSED: 5/5 check(s) passed.`
- Dazu das Gate als Job (Windows mit AutoIt und Python):
  `powershell -ExecutionPolicy Bypass -File scripts\gate_job.ps1 -Branch <branch>`
  endet mit einer `FINAL:`-Zeile, in der `gate PASSED 5/5` steht, `render` und
  `live` auf `green`, Build und Smoke für x64 und x86 auf `green`, jeder der
  neun Rot-Läufe auf `right reason` und `restored 0`. Die Proof-Bilder pusht
  es nur auf einen Branch `fleet/*`. Was die Läufe prüfen, steht in
  [QUALITY_GATE.md](QUALITY_GATE.md).

## A12 - Fenster auf einem Monitor mit anderer Skalierung

- Schritte: Auf einem Schreibtisch mit mindestens zwei verschiedenen
  Anzeigeskalierungen das Hauptfenster auf einen Monitor mit der anderen
  Skalierung fahren. Groesse des Fensters, der Titel und die Tasten mit der
  Windows-Einstellung dieses Monitors vergleichen. Den Konfigurationsdialog
  dort oeffnen und seine Texte pruefen.
- Erwartung: Das Hauptfenster ist so gross wie seine Einheiten mal der
  Anzeigeskalierung des Monitors, auf dem es steht - auf einem Monitor mit
  200 % also doppelt so gross in Pixeln wie auf einem mit 100 %, und
  physisch genauso gross. Die Schrift des Titels ist entsprechend groesser
  und laeuft nicht aus ihrer Zeile. Der Konfigurationsdialog entsteht auf dem
  Monitor des Sliders und traegt die Schriften dieses Monitors.
- Automatisierung: `tests\probe_dpi_move.au3` (misst das Verhalten von
  Windows und AutoIt), der `live`-Proof in `tests\proof_windows.au3` (misst
  das Hauptfenster auf einem Monitor mit anderer Skalierung), das
  Referenzmodell `window_scale` in `tests\tools\display_env_model.py`.
