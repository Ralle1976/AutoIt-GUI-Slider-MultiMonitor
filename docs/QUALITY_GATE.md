# Das Quality-Gate

Drei Läufe prüfen das Repository. Jeder verlangt, was der vorige bestanden
hat, und fügt hinzu, was nur Windows und AutoIt zeigen können.

| Lauf | Befehl | Voraussetzung | Ende |
| --- | --- | --- | --- |
| Offline-Suite | `python tests/run_checks.py` | Python 3.10+ | `All checks passed`, Exit-Code 0 |
| Komplett-Gate | `python scripts/run_checks.py` | Windows, AutoIt, interaktiver Desktop | `Gate PASSED: 5/5 check(s) passed.` |
| Job-Gate | `powershell -ExecutionPolicy Bypass -File scripts\gate_job.ps1 -Branch <branch>` | dasselbe, Git, Zugriff auf das Repository | eine `FINAL:`-Zeile, immer Exit-Code 0 |

## Offline-Suite

`python tests/run_checks.py` braucht weder Windows noch Netzwerk. Der erste
Schritt ist Au3Check - aber nur, wenn AutoIt installiert ist; fehlt es, wird der
Schritt übersprungen. Dann laufen der statische Analyzer und zwölf Python-Tests:
die Referenzmodelle (`test_geometry`, `test_geometry_model`, `test_display_env`,
`test_visual_layout_model`, `test_slide_lifecycle`), die Quell-Guards
(`test_source_guards`, `test_visualizer_guards`) und die Selbsttests der Regeln
(`test_analyzer_rules`, `test_file_rules`, `test_facade_guards`,
`test_tray_guard`, `test_frame_rule`).

In CI läuft die Suite bei jedem Pull Request und bei jedem Push auf `main`
(Workflow `Offline Checks`); der Hygiene-Check läuft separat (Workflow
`Public Hygiene Gate`).

### Die Werkzeuge unter `tests/tools/`

| Datei | Zweck |
| --- | --- |
| `au3_parser.py` | AutoIt-Parser (Includes, Funktionen) |
| `au3_rules.py` | Regeln des statischen Analyzers: `DEVMODEW`, Includes, Encoding, Secret-Muster, Build-Artefakte, Tray, `DllCall`-Ausgabeparameter, GDI+-Bilanz |
| `au3_symbol_rules.py` | Symbol- und Deklarationsregeln, je Programm |
| `au3_file_rules.py` | Datei-Regeln `SYM004` und `VAR002`: was Au3Check sieht, wenn es eine Datei allein prüft - eine Funktion aus einem Modul, das die Datei nicht einbindet; ein Global, dessen Deklaration erst nach ihrer Verwendung liegt |
| `au3_frame_rule.py` | Frame-Regel `FRAME001` und `FRAME002`: der Schlüssel eines Frames nennt jeden Eingang des Zeichnens; das Update nimmt ihn vor dem Zeichnen, das Schließen vergisst ihn |
| `au3_source_guards.py` | Regression-Guards (Monitor-Index, DPI, sichtbarer Rand) |
| `au3_slide_rules.py` | Guards für Parken/Einfahren und die öffentliche API (`REG010` bis `REG020`, `API001` bis `API007`) |
| `au3_tray_rule.py` | Guard `TRAY001`: Jeder Tray-Eintrag erreicht das Programm (OnEvent-Modus) |
| `au3_static_analyzer.py` | CLI des statischen Analyzers: führt alle Regeln über alle AutoIt-Programme aus |
| `geometry_model.py` | Referenzmodell der Koordinaten-Mathematik |
| `display_env_model.py` | Referenzmodell von DPI-Awareness und Layout-Wechseln |
| `visual_layout_model.py` | Referenzmodell des Visualizer-Layouts |
| `test_geometry.py` | DEVMODEW-Layout und Slide-Out-Geometrie |
| `test_geometry_model.py` | Hit-Test, Nachbar-Erkennung, Desktop-Grenzen, Monitor-Reihenfolge, Clamping - auch mit negativen Koordinaten |
| `test_display_env.py` | das Referenzmodell zu DPI-Awareness und Layout-Wechseln |
| `test_visual_layout_model.py` | das Referenzmodell des Visualizer-Layouts |
| `test_slide_lifecycle.py` | Parkziel, Einfahr-Position und verloren-Regel im Referenzmodell |
| `test_source_guards.py` | die AutoIt-Quellen halten die Regeln, auf die das Modell baut |
| `test_visualizer_guards.py` | Quell-Guards des Visualizers: ein Layout für Zeichnen und Hit-Test, DPI nur als Beschriftung, Schriften in Pixeln |
| `test_analyzer_rules.py` | jede Analyzer-Regel meldet eine synthetische Verletzung, korrekten Code nicht |
| `test_file_rules.py` | die Datei-Regeln `SYM004` und `VAR002` |
| `test_facade_guards.py` | die Guards für Parken/Einfahren und die öffentliche API |
| `test_tray_guard.py` | die Tray-Regel `TRAY001` und das Tray-Wiring der Quellen |
| `test_frame_rule.py` | die Frame-Regeln `FRAME001` und `FRAME002` |
| `tests/probe_dpi_move.au3` | Messung: was ein Fenster auf einem Monitor mit anderer Anzeigeskalierung tut - die DPI des Fensters folgt dem Monitor, seine Groesse und seine Schrift nicht |
| `tests/probe_control_api.au3` | Messung: welcher Aufruf ein Control verschiebt - `GUICtrlSetPos` verschiebt, `SetWindowPos` verschiebt und misst |

## Komplett-Gate

`python scripts/run_checks.py` prüft fünf Dinge und sagt zu jedem, ob es
bestanden hat:

1. **Hygiene** - `scripts/check_public_hygiene.py` ohne Fundstelle
2. **Offline-Checks** - die Suite von oben
3. **Au3Check** - jede `.au3`-Datei für sich, aus ihrem Ordner, im Strict-Modus
4. **Build** - `src/main.au3` mit Aut2Exe für x86 und x64, ohne UPX; die
   Architecture der gebauten Datei wird gegen die geforderte geprüft
5. **Tests** - die elf Skripte unter `tests/`, jedes mit 120 Sekunden Zeit

Ein Skript gilt als fehlgeschlagen, wenn es nicht mit Exit-Code 0 endet oder
eine Zeile mit `[error` oder `fehler` schreibt. Ohne AutoIt zählen Au3Check,
Build und Tests als **fehlgeschlagen** (`AutoIt toolchain not found`) - nur die
Offline-Suite überspringt Au3Check. Liegt AutoIt nicht im Standardpfad, gibt
man den Ordner mit `--autoit-dir` oder in der Umgebungsvariable `AUTOIT_DIR` an.

| Skript | Prüft |
| --- | --- |
| `test_monitor_detection.au3` | die Monitor-Erkennung |
| `test_dpi_scaling.au3` | die DPI je Monitor gegen die API und das Layout des Visualizers - öffnet kein Fenster |
| `test_visual_layout.au3` | das gezeichnete Layout: Lücken und Stapel bleiben erhalten |
| `test_visual_helpers.au3` | die reinen Helfer des Visualizer-Layouts (Legende, Marker) |
| `test_slide_geometry.au3` | Park- und Einfahr-Geometrie mit eingespeisten Monitor-Layouts - braucht keinen Desktop |
| `test_slide_lifecycle.au3` | Parken und Einfahren mit einem echten Fenster |
| `test_slider_facade.au3` | die öffentliche `_SliderSystem_*`-API, mit einem echten Fenster |
| `test_auto_slide.au3` | Auto-Slide; öffnet Fenster, die das Gate nach 3 Sekunden schließt |
| `test_monitor_debug.au3` | zeigt alle erkannten Monitore; öffnet Dialoge, die das Gate nach 1 Sekunde schließt |
| `debug_monitors.au3` | die zwei Erkennungsmethoden und die Grenzen des virtuellen Desktops, als Ausgabe auf der Konsole |
| `capture_proof.au3` | der visuelle Proof im `render`-Lauf |

## Job-Gate

`scripts/gate_job.ps1` fasst alles zu einem Lauf für einen Branch zusammen -
auf dem Rechner des Gates etwa fünf Minuten:

```bash
powershell -ExecutionPolicy Bypass -File scripts\gate_job.ps1 -Branch fleet/job-<id> [-Leaf <name>]
```

1. **Vorbereitung.** Eine verwaiste Kopie der App aus einem früheren Lauf des
   Gates wird beendet - nur eine, die unter dem Arbeitsordner eines solchen
   Laufs liegt; nichts sonst wird beendet. Dann wird der Branch nach
   `%TEMP%\<Blatt>\repo` geklont. Fehlt der Branch, der Klon, AutoIt oder
   Python, endet der Lauf mit `NO-BRANCH`, `NO-CLONE`, `NO-AUTOIT` oder
   `NO-PYTHON` und Exit-Code 1.
2. **Komplett-Gate** auf dem Klon: `python scripts/run_checks.py`.
3. **Proof** `render` und `live`.
4. **Bilder.** Sind beide Proof-Läufe streng grün, werden ihre PNGs nach
   `docs/screenshots/` kopiert und auf den Branch gepusht - und nur auf einen
   Branch `fleet/*`.
5. **Rot-Läufe 1 und 2**, dann die **Builds** x64 und x86 mit je einem Smoke,
   dann **Rot-Läufe 3 bis 9**.
6. **Aufräumen.** `RESTORED` zählt die Dateien, die nach dem Zurücksetzen der
   Rot-Läufe noch verändert sind (0 erwartet); `LEFT` zählt die Prozesse des
   Laufs, die noch laufen (0 erwartet). Ist alles streng grün, verschwindet der
   Arbeitsordner; sonst bleibt er für die Nacharbeit (`WORK KEPT`).

Der Lauf endet immer mit Exit-Code 0 und einer `FINAL:`-Zeile. Ob er bestanden
ist, sagt nur diese Zeile. Sie fasst jeden Teil als `bestanden/fehlgeschlagen/
Fehler/übersprungen` zusammen und bezeichnet ihn so:

| Teil | bestanden, wenn |
| --- | --- |
| Komplett-Gate | `gate PASSED 5/5` |
| `render`, `live` | `green`: mindestens eine Prüfung, keine fehlgeschlagen, keine mit Fehler, keine übersprungen, Exit-Code 0, keine Zeitüberschreitung - und das Skript druckte `All N check(s) passed` |
| Smoke x64, x86 | `green` wie oben, nur dürfen Prüfungen übersprungen sein |
| Rot-Lauf | `right reason`: mindestens eine fehlgeschlagene Prüfung, Exit-Code 1, keine Zeitüberschreitung, das Skript erreichte sein eigenes Ende (`[ERROR] N of M check(s) failed`) - und eine fehlgeschlagene Zeile nennt den Grund, für den der Fehler eingebaut wurde |
| Aufräumen | `restored 0`, `stale-app 0 left 0`, `work-removed True` |

## Der visuelle Proof

`tests/capture_proof.au3` schreibt PNG-Bilder dessen, was der Visualizer
zeichnet, und liest den gezeichneten Backbuffer Pixel für Pixel gegen das, was
er zeigen soll (`tests/proof_pixels.au3`). Die Bilder gehen nach
`tests/output/proof/`; in Bilder kommen nur Fenster des Proof selbst.

- **`render`** (Standard; gehört zum Komplett-Gate): zehn Desk-Layouts aus
  synthetischen Monitordaten - Lücke, Stapel, Naht, zwölf in einer Reihe, ein
  Einzelmonitor, ein Desk aus dreien - und drei davon noch einmal bei
  erzwungenen 200 %. Dieselben Bilder auf jedem Rechner.
- **`live`** (`tests\capture_proof.au3 live`; gehört zum Job-Gate): der echte
  Desk dieser Maschine. Das Fenster fährt über die öffentliche API auf jeden
  Monitor und an alle vier Kanten; geprüft werden die Farbe jedes Monitors und
  der Marker des Fensters. Dazu kommen die Fenster der App
  (`tests/proof_windows.au3`), das Neuzeichnen auf Anforderung von Windows -
  nach einem Frame und mitten in einem (`tests/proof_repaint.au3`) - und die
  Ruhe (`tests/proof_frame.au3`): 20 Updates, die nichts ändern, zeichnen
  keinen Frame; die Maus über einem Monitor zeichnet; 20 weitere zeichnen
  wieder nicht.

  Das Hauptfenster wird zusaetzlich auf einem Monitor mit **anderer
  Anzeigeskalierung** gemessen: seine Breite und Hoehe, die Breite seines
  Titels und der Platz seiner Texte. Auf einem Rechner mit nur einer
  Skalierung sagt der Lauf `[SKIP]`, weil dort nichts zu beweisen ist.

Beide Läufe messen die Texte mit den Schriften des Visualizers gegen ihre
Zeilen (`tests/proof_text.au3`). Eine Prüfung, die nicht stimmt, endet den
Lauf mit Exit-Code 1 und einer `[FAIL]`-Zeile. Messwerte - die Größe des
Bildes, die Zeit eines Frames - stehen in `[info]`-Zeilen und gehören nie in
den Namen einer Prüfung.

## Der Smoke der kompilierten App

`tests/exe_smoke.au3` startet eine frisch gebaute `GUI-Slider.exe` und prüft sie
von außen - über 30 Prüfungen je Architecture:

- Start, Parken per Klick auf den rechten Button und Zurückholen; eine Fahrt
  endet, wo sie soll
- der Visualizer zeigt die Monitor-Karte, nachdem der Smoke ihn bat, sich neu zu
  zeichnen - im Bild und auf dem Bildschirm -, und zwar einen ganzen Frame mit
  Info-Button
- das Bild des Hauptfensters zeigt seine fünf Buttons (`tests/smoke_main.au3`),
  und der Bildschirm zeigt den linken, wo das Bild ihn zeigt
- **Ruhe**: bevor etwas fährt, misst der Smoke die Prozessortime der App über
  zehn Sekunden in fünf Scheiben - höchstens 2 % eines Kerns. Die `[info]`-Zeile
  nennt jede Scheibe und wie weit der Cursor der Maschine unterdessen wanderte
  (bis drei Pixel gelten als Stillstand): Ein Cursor, der die Karte des
  Visualizers kreuzt, lässt ihn zeichnen - der Aufwand einer Eingabe, nicht der
  Ruhe. Über der Grenze mit bewegtem Cursor misst der Smoke neu, höchstens
  dreimal; die letzte Messung zählt, und ihre Zeile sagt, dass der Cursor sich
  bewegte
- jede gestartete Kopie endet mit `WM_CLOSE` und mit `SC_CLOSE` (Alt+F4) mit
  Exit-Code 0, und es bleibt keine zurück

In ein Bild kommt nur der Inhalt eines Fensters (`PrintWindow`,
`tests/smoke_capture.au3`), nie der Bildschirm dahinter. Die Texte der Fenster
der App misst der Smoke nicht: über Prozessgrenzen gemessen, bewiesen sie
nichts (`tests/control_text.au3`) - sie misst der `live`-Proof im eigenen
Prozess.

## Die neun Rot-Läufe

Grün beweist nur, dass nichts fiel. Deshalb baut das Job-Gate neun Fehler ein,
die die Prüfungen einmal verpasst haben oder verpassen könnten, und verlangt,
dass jeweils die zuständige Prüfung rot wird - mit ihrem eigenen Grund in der
`[FAIL]`-Zeile, nicht mit einem Absturz.

| # | Tag | Eingebauter Fehler | Lauf | Muss melden |
| --- | --- | --- | --- | --- |
| 1 | `red-draw` | `VisualizationDraw.au3`: `_DrawMonitors()` auskommentiert | Proof `render` | `monitor N …`, `the marker of the window …` oder `the frame of the window …` |
| 2 | `red-font` | `VisualizationDraw.au3`: jede Schrift doppelt so groß (`$iPoints * 8 / 3`) | Proof `live` | `live: the title …`, `the subtitle …`, `the hint line …` oder `the legend of monitor N … fits its …` |
| 3 | `red-gui` | `DpiAwareness.au3`: der Faktor eines Monitors halbiert (`$iDpi / $DPI_DEFAULT / 2`) - die Fenster der App halb so groß, ihre Schriften unverändert | Proof `live` | `live: the texts of the config dialog` oder `main window fit their controls` |
| 4 | `red-repaint` | `Visualization.au3`: der Handler zeichnet die Kopie des letzten Frames nicht in den Gerätekontext der Anfrage | Proof `live` | `live: asked to draw itself again, the visualizer draws the map into the request` |
| 5 | `red-paint` | `VisualizationDraw.au3`: der Frame wird nicht mehr in das Fenster kopiert; `Visualization.au3`: der `WM_ERASEBKGND`-Handler wird nicht mehr angemeldet | Build x64, Smoke | `exe-visualizer: the image shows the monitor map` |
| 6 | `red-frame` | `Visualization.au3`: der Handler zeichnet den Backbuffer statt der Kopie des letzten Frames | Proof `live` | `live: asked to draw itself again in the middle of a frame` |
| 7 | `red-number` | `MonitorDetection.au3`: der Name "Monitor N" um eins verschoben | Proof `live` | `live: the main window numbers the monitor as the map does` |
| 8 | `red-buttons` | `MainWindow.au3`: die Center-Taste auf 390 statt 190 Einheiten Höhe - sie liegt außerhalb des Fensters | Build x64, Smoke | `exe-main: the image shows the buttons of the main window` |
| 9 | `red-rest` | `Visualization.au3`: der Vergleich mit dem Schlüssel des letzten Frames auskommentiert - jeder Update zeichnet | Proof `live`, Build x64, Smoke mit der Grenze 1 % | live: `live: at rest, N updates draw no frame`; Smoke: `the app at rest costs at most 1 % of one core` |

Nach jedem Rot-Lauf setzt das Gate die Datei zurück. Der Smoke von Lauf 9
schreibt, was das ständige Zeichnen kostet, in eine `RED-REST-IDLE`-Zeile, und
misst mit der Grenze 1 % statt 2 %: Der eingebaute Fehler kostete in zwei
Läufen 2,8 % und 7,3 % eines Kerns - der erste 0,8 Punkte über der Grenze von
2 %, zu knapp für einen Lauf, der zuverlässig rot werden soll.

## Was ein rotes Gate schon gekostet hat

- **Ein Hex-Literal ab `0x80000000` ist in AutoIt ein negatives Int32.** Ein aus
  einer Bitmap gelesenes Pixel kommt aber als Int64 zurück: `0xFFFF00FF` ist im
  Quelltext `-65281`, gelesen wird `4294902015` - als ganze Werte nie gleich.
  Farben kanalweise vergleichen: `BitAND($iColor, 0xFFFFFF) = 0xFF00FF`.
- **`IsDllStruct()`**, nicht `IsStruct()`: Au3Check meldet die zweite als
  undefinierte Funktion.
- **Eine vierteilige Versionszahl in einer `.au3`-Zeile** (etwa `3.3.18.0`)
  sieht für die Regel `SEC001` wie eine IP-Adresse aus - außer in einer Zeile
  mit `Version:`. In AutoIt-Quellen Versionen dreiteilig schreiben.
- **Eine Datei, die als Teil ihres Programms sauber ist, kann allein
  durchfallen.** Au3Check kennt nur die Includes der Datei: Eine Funktion aus
  einem Modul, das die Datei nicht einbindet, ist dort undefiniert (`SYM004`);
  ein Global, das erst nach seiner Verwendung deklariert wird, heißt dort
  "possibly used before declaration" - und schon eine Warnung lässt die Datei
  durchfallen (`VAR002`).
- **Der Smoke misst keine Texte der App.** Über Prozessgrenzen gemessen,
  bewiesen sie nichts; der `live`-Proof misst sie im eigenen Prozess.
- **Ein Bild, das nur "nicht schwarz" prüft, lässt ein leeres Fenster
  bestehen.** Ein Gate schob einmal das Bild eines Hauptfensters, das zwei
  Beschriftungen und keinen Button zeigte, und der Smoke sagte nichts. Jetzt
  liest `tests/smoke_main.au3` die fünf Buttons.
- **Zwei gleiche Messwerte sind keine Ruhe.** `_SmokeWaitSlide()` nahm zwei
  übereinstimmende Messungen für "das Fenster steht". Jetzt steht ein Fenster
  erst, wenn es eine halbe Sekunde nicht mehr unterwegs war.
- **Ein Gate maß 7 % in Ruhe, und keine Zeile sagte warum.** Das Gate davor
  maß 0 % auf demselben Produktstand, und die Ruhe-Prüfung des `live`-Proofs
  bestand im selben Lauf. Ob der Cursor der Maschine die Karte kreuzte, ließ
  sich hinterher nicht mehr feststellen. Seitdem schreibt die `idle:`-Zeile
  die Scheiben und den Weg des Cursors, und eine gestörte Messung über der
  Grenze zählt nicht. Ein gezielter Lauf danach: 100 Maus-Nachrichten, die
  die Karte in zehn Sekunden kreuzen, kosteten 2 und 4,3 % eines Kerns; der
  aktivierte Visualizer allein 0,9 und 1,3 %; und in allen neun Messungen
  des Laufs bewegte sich der Cursor der Maschine. Der nächste Lauf maß in
  Scheiben: die unveränderte App 1,9 % (x64) und 1,7 % (x86) bei einem
  Cursor, der 150 und 1382 Pixel wanderte, und den Stand ohne Frame-Schlüssel
  7,3 % bei stillem Cursor. Das nächste volle Gate maß denselben Fehler bei
  2,8 % - 0,8 Punkte über der Grenze. Der Rot-Lauf gibt dem Smoke deshalb
  die Grenze 1 %.
- **Windows PowerShell 5.1 bricht bei `$ErrorActionPreference = "Stop"` ab**,
  sobald es die stderr-Ausgabe eines nativen Programms einfängt (`2>&1`) -
  mitten im Gate. Das Gate-Skript setzt deshalb ausdrücklich `"Continue"`.
