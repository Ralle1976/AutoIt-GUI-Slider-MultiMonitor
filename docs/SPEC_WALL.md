# Spezifikationswand (SPEC_WALL)

Verbindliche Spezifikation des nächsten Pflicht-Meilensteins **Public-main Go**
(Konsolidierung des Stands auf `main`): Zielbild, Benchmark, EGM-Audit,
Umsetzung und die Kriterien für das Go.

| | |
| --- | --- |
| Audit-Stand | `c23908b` – Wave 2 (`_SliderSystem_*`-Fassade, `SYM003`, Windows-Gate 5/5) |
| Audit-Datum | 2026-12-06 |
| Umsetzungsstand | `48af386` – Wave 3 (Park-Lebenszyklus, eine öffentliche API, Korrektur E7 und E8); Windows-Gate 5/5 |
| Bezug | [README.md](../README.md) · [ARCHITECTURE.md](ARCHITECTURE.md) · [ACCEPTANCE_TESTS.md](ACCEPTANCE_TESTS.md) |

## 1. Zielbild

Das Produkt ist ein AutoIt-Werkzeug für ein Fenster und mehrere Monitore: Es
bewegt ein GUI zwischen den Monitoren und "parkt" es an einer freien Kante -
nur ein schmaler Rand bleibt sichtbar, der Rest ragt aus dem Bild. Dazu
kommen vier Slider-Modi, Auto-Slide über den sichtbaren Rand, ein
Visualizer, Hot-Plug und gemischte DPI-Skalierung. Ein eigenes Programm
nutzt dasselbe über die UDF `SliderSystem.au3`.

## 2. Benchmark: Was ein Nutzer vom Parken erwartet

Abgeleitet vom Verhalten etablierter Ein-/Ausblend-Mechaniken
(automatisch ausblendende Taskleiste, seitliche Leiste), nicht vom
vorhandenen Code:

| Nr. | Erwartung | Warum |
| --- | --- | --- |
| B1 | Ein geparktes Fenster bleibt liegen, bis ich es zurückrufe | Sonst ist Parken kein Zustand, sondern ein Flackern |
| B2 | Es kommt dorthin zurück, wo es vor dem Ausfahren stand | Ein festes Ziel verschiebt das Fenster bei jeder Nutzung |
| B3 | Ziehe ich den Monitor ab, an dem es hängt, darf es nicht verschwinden | Ein unsichtbares Fenster macht das Werkzeug bis zum Neustart unbrauchbar |
| B4 | Minimieren, Layout-Wechsel und Auto-Slide kämpfen nicht gegen den Parkzustand | Jede Gegenbewegung wirkt wie ein Fehler |
| B5 | Ich kann den Zustand abfragen und "einfahren" auslösen | Gilt für den Nutzer (Hotkey, Tray) und für den Einbinde-Programmierer |

## 3. Rollen-Review vor der Umsetzung

| Rolle | Frage | Entscheidung |
| --- | --- | --- |
| Produktleitung | Was fehlt für das Go? | Das nachgeordnete EGM-Audit und ein echter Nutzer-Fortschritt. Gewählt: der Park-Lebenszyklus - er war der größte offene Funktionsfehler, und ohne ihn ist Auto-Slide unbrauchbar |
| Architektur | Wo liegt die Logik, wer besitzt sie? | Reine Koordinaten-Mathematik ohne Win32-Aufrufe in `SlideGeometry.au3`; genau eine Implementierung der öffentlichen API |
| UX/Handling | Was erlebt der Nutzer? | Zurück zur Herkunftsposition; verschoben -> 50 px innerhalb der Kante; kein automatisches Einholen; Rückholweg über Hotkey, Tray und UDF |
| Sicherheit / Zero-Leak | Kommt etwas Neues nach außen? | Keine neuen externen Aufrufe; Test-Logs liegen unter `%TEMP%`; Hygiene-Check mit 0 Fundstellen bleibt Pflicht |
| QA | Woran wird "richtig" festgemacht? | Python-Referenzmodell als Orakel; AutoIt-Tests gegen dasselbe Orakel; Source-Guards gegen Rückfall |

## 4. EGM-Audit gegen `c23908b`

### 4.1 Elefanten im Raum

**E1 - Geparkte Fenster wurden nach 100 ms wieder eingeholt** (kritisch)

- Befund: `_IsWindowOutOfBounds()` maß jedes Fenster mit "mindestens
  100 px sichtbar". Ein geparktes Fenster zeigt aber nur
  `$g_iVisibleEdgePixels` (Standard 8 px).
- Folge: Die Hauptschleife (Takt 100 ms) und jeder Layout-Wechsel meldeten
  jedes ausgefahrene Fenster als verloren und zentrierten es. Mit Auto-Slide
  entstand daraus eine Endlosschleife ausfahren -> zurückholen -> ausfahren.
  B1 und B4 verletzt.
- Behebung: Die Regel ist park-bewusst. Ein geparktes Fenster gilt nur als
  verloren, wenn sein sichtbarer Rand keinen Monitor mehr berührt (B3).
- Nachweis: `REG014`; `tests/test_slide_geometry.au3` (lost rule),
  `tests/test_slide_lifecycle.au3` (main loop, layout refresh).

**E2 - Einfahren vergaß die Herkunftsposition**

- Befund: Das Einfahren steuerte immer 50 px innerhalb der Kante an.
- Folge: Jedes Ein- und Ausfahren verschiebt das Fenster; die Arbeitshaltung
  geht verloren. B2 verletzt.
- Behebung: Beim Ausfahren wird die Position vor dem Ausfahren gemerkt und
  das Parkziel gespeichert. Das Einfahren vergleicht mit dem gespeicherten
  Ziel und kehrt zur gemerkten Position zurück, solange sie erreichbar ist.
- Nachweis: `REG013`, `REG017`, `REG018`, `REG019`;
  `tests/test_slide_geometry.au3`, `tests/test_slide_lifecycle.au3`.

**E3 - Zwei Implementierungen der öffentlichen API**

- Befund: Die Datei `SliderSystem.au3` im Wurzelverzeichnis (UDF 2.1.0,
  17 Funktionen, Konfigurationsdialog) und `src/modules/SliderSystem.au3`
  (16 Funktionen, ohne Einfahren) existierten nebeneinander. Die zweite
  Variante stellte beim Initialisieren die DPI-Awareness des Host-Prozesses
  um, lud eine Konfiguration und öffnete unter `ShowConfig()` eine Datei.
  Die README beschrieb einen Mischzustand aus beiden.
- Folge: Je nach Include-Pfad anderes Verhalten; das Schnellstart-Beispiel
  versprach Funktionen mit anderer Wirkung als dokumentiert.
- Behebung: Die Datei im Wurzelverzeichnis ist nur der Include-Pfad.
  `src/modules/SliderSystem.au3` ist die einzige Implementierung
  (17 Funktionen), die README listet genau diese.
- Nachweis: `API001` bis `API007`; `tests/test_slider_facade.au3`.

**E4 - Unbekannter Modusname stellte auf Standard**

- Befund: `_SliderSystem_SetMode()` setzte alle Modus-Flags zurück und lehnte
  den Namen erst danach ab.
- Folge: Der Modus "Standard" war aktiv, obwohl der Aufruf `False` meldete.
- Behebung: Die Prüfung läuft vor dem Reset; ein unbekannter Name ändert
  nichts und meldet `@error` 2.
- Nachweis: `tests/test_slider_facade.au3` (set mode).

**E5 - Minimierte Fenster galten in jedem Durchlauf als verloren**

- Befund: Ein minimiertes Fenster meldet die Position -32000/-32000.
  Hauptschleife und Layout-Wechsel prüften ohne Rücksicht auf den Zustand.
- Folge: Alle 100 ms eine Warnung im Log und ein Zentrierversuch; das Log
  wird unbrauchbar. B4 verletzt.
- Behebung: Beide Aufrufer überspringen minimierte Fenster.
- Nachweis: `REG015`, `REG016`; `tests/test_slide_lifecycle.au3`
  (minimized window).

**E6 - Schwächen der Fassade**

- `@error` von `_SlideWindow()` ging beim Aktualisieren des Visualizers
  verloren, und nach einer erfolgreichen Fahrt stand noch der `@error` der
  letzten internen Zeile. Jetzt setzt die Fahrt `@error` auf jedem Ausstieg
  (`REG020`) und die Fassade reicht ihn durch.
- Der Konfigurationsdialog erkannte die Monitore neu und verschob damit die
  Monitor-Nummern, die er gerade anzeigt. Jetzt arbeitet er mit der
  aktuellen Geometrie.
- Anfragen vor der Initialisierung und während einer Animation wurden ohne
  Widerspruch angenommen. Jetzt melden sie `@error` 1 bzw.
  `$ERR_ANIMATION_ACTIVE`, ohne etwas zu ändern.
- Im Dialog blieb nach gescheitertem Öffnen das Visualizer-Flag gesetzt.
  Jetzt folgt das Flag dem Zustand des Fensters.

**E7 - Der DPI-Fallback las eine Zeile hinter dem Array-Ende**

- Befund: `_CalculateMonitorScaling()` prüfte die Grenze des Details-Arrays
  mit `>=`. Die Erkennung füllt das Array nur im erweiterten Pfad; der
  Normalpfad (Basis-Methode) lässt es bei seiner Zeile 0.
- Folge: Für Monitor 1 war die Bedingung wahr, der Zugriff auf Zeile 1
  beendete den Prozess mit einem Laufzeitfehler - überall, wo die
  Skalierung berechnet wird: beim Öffnen des Visualizers und bei jedem
  Layout-Wechsel.
- Auslöser (gemessen): Das Windows-Gate, erster Lauf - zwei der sieben
  Testskripte brachen ab. Kein Offline-Check kann einen Laufzeitabbruch
  zeigen. Eingeführt mit der Härtung `b3bb9e3` auf dem Konsolidierungszweig,
  nie auf `main`.
- Behebung: Streng hinter dem letzten Index, dazu die zweite Dimension
  prüfen - wie in `MonitorDetection.au3`.
- Nachweis: Quell-Guard (strict bounds) in `test_source_guards.py`;
  Windows-Gate auf `6878108`: 5/5, 7/7 Testskripte.

**E8 - Die DPI-Abfrage lieferte immer 0, der Visualizer zeichnete verzerrt**

- Befund: `_GetMonitorDpi()` übergab die Ausgabeparameter von
  `GetDpiForMonitor` als Variablen. AutoIt schreibt einen Ausgabeparameter
  nicht in die übergebene Variable zurück - der Wert steht nur im
  Rückgabe-Array. Gelesen wurde für jeden Monitor 0.
- Folge: Der Absturz aus E7 saß in genau diesem Fallback - er lief für
  jeden Monitor, weil die Abfrage nie etwas lieferte. Die Skalierung wurde
  geraten, aus der Auflösung (2560x1440 galt als "150 %"), und der
  Visualizer multiplizierte die Rechtecke mit diesem Faktor. In einem
  per-monitor-aware Prozess sind die Rechtecke aber schon physisch: Jeder
  skalierte Monitor wurde um genau seinen Skalierungsfaktor zu groß
  gezeichnet. Die Roadmap beschrieb gleichwohl "read instead of guessed".
- Nachweis (gemessen, Drei-Monitor-Setup mit 100 %, 150 % und 200 %): Mit
  den Quellen vor der Korrektur fällt `tests/test_dpi_scaling.au3` mit 4 von
  9 Checks durch - DPI 0, Monitor 2 und 3 in anderem Maßstab. Mit den
  korrigierten besteht er 12 von 12. Die Offline-Checks sahen den Fehler
  nicht: keine Regel, kein Guard.
- Behebung: Wert aus dem Rückgabe-Array (`$aDpi[3]`), dazu das HRESULT der
  Funktion prüfen. `_GetMonitorDrawScale()` zeichnet im per-monitor-Modus
  mit Faktor 1 und sonst mit dem Skalierungsfaktor, den der Prozess sieht -
  Geometrie, Beschriftung und Treffer-Test nutzen denselben.
- Härtung: Analyzer-Regel `DLL001` (keine Variable als Ausgabeparameter von
  `DllCall`), Quell-Guards, Referenzmodell (`reported_dpi`, `draw_scale`),
  `tests/test_dpi_scaling.au3` im Komplett-Gate.
- Grenzen (bewusst): Ohne `Shcore.dll` (vor Windows 8.1) meldet die
  Schnittstelle nichts; dann rät die Auflösungs-Heuristik weiter. In einem
  system-aware Prozess liefert sie für jeden Monitor die System-DPI - die
  Beschriftung stimmt dort nur für Monitore mit der System-Skalierung, die
  Proportionen bleiben. Laut Microsoft-Dokumentation ist sie nicht selbst
  DPI-fähig; im per-monitor-Modus hängt deshalb nur die Beschriftung von
  ihr, nicht die Geometrie. Beide Fehler lebten nur im
  Konsolidierungszweig - `main` hat kein DPI-Modul.

**E9 - Die Fenster der App wuchsen mit dem Bildschirm, nicht mit ihrem Monitor**

- Befund: `_ScaleGui()` liest die Anzeigeskalierung des Bildschirms - einmal
  fuer den Prozess, geholt aus dem DC des Desktops. Die Fenster der App
  (Hauptfenster, Konfigurationsdialog) tragen ihre Masse in Einheiten von
  100 % Anzeigeskalierung und wurden mit diesem Faktor angelegt.
- Folge: Auf einem Schreibtisch mit gemischter Skalierung - genau dem Fall,
  fuer den dieses Werkzeug gebaut ist - behielten die Fenster die Groesse der
  System-Skalierung. Auf einem Monitor mit 200 % war die Palette halb so
  gross wie sie sein musste. Die README nannte das als bekannte Grenze.
- Nachweis (gemessen, Drei-Monitor-Setup mit 100 %, 150 % und 200 %): Die
  DPI des Fensters folgt dem Monitor (`GetDpiForWindow`: 96, 144, 192), aber
  Fenster, Controls und Schrift nicht: eine Schrift in Punkt blieb auf allen
  drei Monitoren 193x24 Pixel gross, weil AutoIt sie aus dem Bildschirm des
  Prozesses rechnet. `tests/probe_dpi_move.au3` misst das nach.
- Behebung: Der Faktor eines Monitors kommt aus seiner DPI
  (`_GetMonitorScale`), in einem per-monitor-aware Prozess; das Hauptfenster
  merkt sich die Lage seiner Controls in Einheiten und legt sie fuer den
  Faktor des Monitors neu an - vor der Fahrt, weil das Parkziel an der
  Groesse des Fensters haengt. Die Schriften bekommen die Punkte des
  Monitors (`_SetWindowFont`): AutoIt rechnet Punkte mit dem Bildschirm des
  Prozesses um, also braucht der Monitor das Verhaeltnis der beiden DPI in
  seinen Punkten. Der Konfigurationsdialog entsteht auf dem Monitor des
  Sliders.
- Haertung: Referenzmodell (`window_scale`, `font_pixels`) mit 44 Checks,
  `tests/test_dpi_scaling.au3` und der `live`-Proof, der das Hauptfenster auf
  einem Monitor mit anderer Skalierung misst.
- Grenzen (bewusst): In einem system-aware Prozess skaliert Windows den
  ganzen Prozess - dort behalten die Fenster die System-Skalierung. Die
  Fenster eines Hosts, der die UDF einbindet, richtet die UDF nicht. Ein
  geparktes Fenster behaelt seine Groesse, bis es wieder einfaehrt.

### 4.2 Zweitmeinung zur Umsetzung

| Einwand | Entscheidung |
| --- | --- |
| Parkt das Fenster an einer Monitor-Naht, kann der "aktuelle Monitor" schon der Nachbar sein; ein aus dem aktuellen Monitor neu berechnetes Parkziel trifft dann daneben | Das Parkziel wird beim Ausfahren gespeichert, das Einfahren vergleicht damit (`REG018`) |
| Erneutes Parken von einer anderen Kante überschreibt die gemerkte Herkunftsposition | Position nur merken, solange das Fenster eingefahren ist (`REG013`); Ziel immer speichern (`REG017`) |
| Die Animation lief über fest 10 Schritte; die eingestellte Schrittzahl wurde ignoriert | Ein Lauf mit `$g_iSlideSteps` Schritten (`REG012`) statt acht fast gleicher Blöcke |
| Fehler des eigentlichen Fahrens gehen beim Visualizer-Update unter; nach Erfolg meldet die Fahrt einen zufälligen `@error` | `_SlideWindow()` setzt `@error` auf jedem Ausstieg (`REG020`), die Fassade reicht ihn durch; geprüft in `tests/test_slider_facade.au3` und `tests/test_slide_lifecycle.au3` |
| Der Konfigurationsdialog ändert den Zustand, den er anzeigen soll | Keine Neuerkennung im Dialog |
| Minimierte Fenster werden in jedem Durchlauf "gefunden" | Beide Aufrufer überspringen sie (`REG015`, `REG016`) |
| Die neue verloren-Regel ändert das Verhalten auf L-förmigen Desktops | Bewusst übernommen, siehe 4.4 und die Tests zum Referenzmodell |

### 4.3 Altlasten - vorhanden, bewusst nicht in dieser Welle

| Nr. | Befund | Einordnung |
| --- | --- | --- |
| A1 | `GUIControl.au3` (1061 Zeilen), `MonitorDetection.au3` (1031), `AutoSlideMode.au3` (545), `examples/simple-example-onevent.au3` (600) liegen über dem Limit von 500 Zeilen | Nur zeilenneutrale Änderungen; die Aufteilung ist eine eigene Welle |
| A2 | `MonitorDetection.au3`: sechs Bedingungen prüfen `@error` und indizieren im selben Ausdruck ein Array (`SC001`) | AutoIt wertet `And`/`Or` nicht kurzschließend; bekanntes Verhalten ohne beobachteten Fehler |
| A3 | `_CorrectMonitorPositions()` wird nirgends aufgerufen (der Aufruf ist auskommentiert) | Toter Code |
| A4 | `src/includes/Settings.au3` wird von keiner Datei eingebunden und liest andere Sektionen als `ConfigManager.au3` und die Beispiel-INI | Zweites, verwaistes Konfigurationssystem |
| A5 | Links/Rechts-Navigation läuft über ein nach X sortiertes Mapping, oben/unten über `_HasAdjacentMonitor()` | Frühe Architektur-Entscheidung; Verhalten ist dokumentiert |
| A6 | `_UpdateVisualization()` setzt den aktiven Monitor anhand der Fenstermitte - nur bei offenem Visualizer | Durch das gespeicherte Parkziel ohne Folge fürs Einfahren |
| A7 | Die Fensternachrichten des Visualizers werden nicht abgemeldet | Ohne Folge, solange der Visualizer einmal pro Prozess läuft |
| A9 | `_FastMoveToMonitor()`, `_SmartMoveToMonitor()`, `_AnimatedMoveToMonitor()` setzen den Parkzustand zurück, aber nicht `$g_bParkedPosValid` | Harmlos: das nächste Ausfahren überschreibt die gemerkte Position, weil das Fenster eingefahren ist |
| A10 | `_RepositionMonitorsSequentially()` hängt die Monitore lückenlos in eine Reihe und übernimmt nur die Y-Position: Horizontale Lücken und übereinanderliegende Monitore zeigt der Visualizer nicht original | Aus dem Code gelesen, nicht am Bildschirm gemessen. Zeichnung und Treffer-Test nutzen dieselbe Geometrie, das Klickziel stimmt. **Erledigt am 6. Dezember 2026:** `_RepositionMonitorsSequentially()` gibt es nicht mehr, `_BuildVisualLayout()` hält Lücken und Stapel - geprüft vom Proof (`render-gap`, `render-stacked`), siehe 8 |

Erledigt in dieser Welle: A8. Die Selbsttests der Analyzer-Regeln liegen
jetzt in `test_analyzer_rules.py` (298 Zeilen), die Quell-Guards in
`test_source_guards.py` (206 Zeilen) - ein reiner Verschiebe-Commit, jeder
Teil für sich grün.

### 4.4 Bewusst in Kauf genommene Verhaltenswechsel

1. Geparkte Fenster werden nie mehr automatisch geholt. Rückholwege: Hotkey
   und Tray-Eintrag "GUI wiederherstellen", `_SliderSystem_SlideIn()`.
2. Die verloren-Regel misst die sichtbare Vereinigung über alle Monitore:
   Ein Fenster im "Loch" eines L-förmigen Desktops gilt jetzt als verloren,
   ein Fenster über einer Naht wird zusammengerechnet.
3. Die UDF stellt die DPI-Awareness des Host-Prozesses nicht mehr um; ein
   DPI-unaware Host bekommt eine Warnung im Log.
4. `_SliderSystem_Init()` lädt keine Konfiguration und meldet keinen
   Layout-Handler an. Der Host ruft `_SliderSystem_RefreshMonitors()` auf
   oder registriert selbst einen Handler.
5. `_SliderSystem_ShowConfig()` öffnet den Konfigurationsdialog, nicht die
   Konfigurationsdatei.
6. Beim Start positioniert `_ShowGUI()` das Fenster am Rand, markiert es
   aber nicht als geparkt.

## 5. Umsetzung der Welle 3

| Schicht | Änderung |
| --- | --- |
| Logik | `src/modules/SlideGeometry.au3` (neu): Parkziel, Einfahr-Ziel, verloren-Regel und sichtbare Ausdehnung - reine Koordinaten, ohne Win32 |
| Logik | `SliderLogic.au3`: Animation in einem Lauf mit konfigurierter Schrittzahl; `_ToggleSlide()` fährt von der Seite ein, an der das Fenster parkt; `_IsWindowOutOfBounds()` ist park-bewusst; `_RecoverLostWindow()` holt auf Wunsch auch ein geparktes Fenster |
| Logik | `MonitorChange.au3`, `main.au3`: verloren-Prüfung überspringt minimierte Fenster |
| Zustand | `GlobalVars.au3`: `$g_aParkedPos`, `$g_bParkedPosValid`, `$g_aParkTarget` |
| API | `SliderSystem.au3` im Wurzelverzeichnis ist der Include-Pfad; `src/modules/SliderSystem.au3` ist die einzige Implementierung, ergänzt um `_SliderSystem_SlideIn()` |
| API | `_SliderSystem_SetMode()` weist unbekannte Namen zurück, bevor etwas geändert wird |
| API | `_SlideWindow()` setzt `@error` auf jedem Ausstieg: 0 im Erfolgsfall, sonst `$ERR_SLIDE_FAILED`; die Fassade liefert nach Erfolg ebenfalls `@error` 0 |
| Handling | `GUIControl.au3`: `_ShowGUI()` markiert die Rand-Position beim Start nicht als Parkzustand |
| Offline-Tests | `geometry_model.py` (Parken, Einfahren, verloren-Regel), `test_slide_lifecycle.py`, `au3_slide_rules.py` (`REG010` bis `REG020`, `API001` bis `API007`), `test_facade_guards.py` |
| Offline-Tests | `au3_rules.py` (`DLL001`: keine Variable als `DllCall`-Ausgabeparameter), `display_env_model.py` (`reported_dpi`, `draw_scale`), Quell-Guards in `test_source_guards.py`; die Selbsttests der Analyzer-Regeln liegen in `test_analyzer_rules.py` (schließt A8) |
| AutoIt-Tests | `tests/assert.au3` (Harness), `tests/test_slide_geometry.au3`, `tests/test_slide_lifecycle.au3`, `tests/test_slider_facade.au3`, `tests/test_dpi_scaling.au3` (liest die DPI direkt aus der API); im Komplett-Gate: 8 Testskripte |
| Härtung | `VisualizationLayout.au3`, `DpiAwareness.au3`: Array-Grenzen strikt - keine Zeile hinter dem letzten Index (E7) |
| Korrektur | `DpiAwareness.au3`: `_GetMonitorDpi()` liest die DPI aus dem Rückgabe-Array von `DllCall` (E8) |
| Korrektur | `VisualizationLayout.au3`, `VisualizationDraw.au3`: `_GetMonitorDrawScale()` - im per-monitor-Modus wird physisch gezeichnet, sonst mit dem gesehenen Skalierungsfaktor (E8) |

## 6. Planungs-Reflexion

**Experten-Linse.** Die sichtbare Vereinigung über alle Monitore ist die
korrekte Messgröße für beliebig angeordnete Monitore; eine Bounding-Box
verurteilt Fenster im Loch eines L-förmigen Desktops fälschlich als sichtbar.
Der einfachere Weg - die Park-Ausnahme an das vorhandene Flag
`$g_bWindowIsOut` hängen statt eine zweite Zustandsvariable einzuführen - ist
gewählt.

**Blind-Spot-Scan.**

- Au3Check läuft nur unter Windows. Die neue AutoIt-Tests sind deshalb
  konservativ geschrieben (keine undeklarierte Variable, `@error` direkt nach
  dem Aufruf sichern).
- Fällt der neue Zustand weg, greift das alte Verhalten: Das Fenster wird
  zentriert. Der Ausfall ist sicher.
- Die GUI-Tests brauchen eine interaktive Sitzung. Was die Sitzung nicht kann
  (minimieren, eine Monitor-Naht), melden sie mit `[SKIP]` statt mit Fehler.
- Logdateien der Tests lägen sonst im Repository und fielen dem
  Hygiene-Check auf; sie liegen unter `%TEMP%`.

**3D-Blick.** Nah: Die Geometrie ist ohne Win32 und offline prüfbar. Mittel:
Die Fassade ist die einzige Implementierung, ein Guard erzwingt das. Fern:
Für das Go sind die Verhaltenswechsel benannt und die Altlasten ehrlich
aufgeführt, statt sie mitzunehmen.

**Advocatus Diaboli.**

- "Das Windows-Gate lief auf diesem Stand noch nicht." Der erste Lauf war
  rot: zwei der sieben Testskripte endeten mit dem Laufzeitfehler aus E7,
  den kein Offline-Check zeigen kann. Nach der Korrektur ist das Gate auf
  `6878108` grün gelaufen - siehe 7.
- "Ein grünes Gate beweist noch keinen korrekten Visualizer." Richtig: E8
  lief auf dem grünen Stand von `6878108` weiter mit. Der neue Test ist
  gegen die Quellen davor rot (4 von 9 Checks) und auf `48af386` grün
  (12 von 12).
- "`GetDpiForMonitor` ist laut Microsoft-Dokumentation nicht DPI-fähig."
  Bekannt: Im per-monitor-Modus hängt nur die Beschriftung von ihr, die
  Geometrie nicht. Auf dem Prüf-Setup meldete sie die eingestellten
  100 %, 150 % und 200 % richtig.
- "Nutzer vermissen das automatische Einholen." Es gab keins, das funktionierte;
  die Rückholwege sind dokumentiert und getestet.
- "Beim Abziehen des Monitors verschwindet das Fenster." Es gilt dann als
  verloren und wird zentriert; für das Parken an der gemeinsamen Kante ist
  der Gegenfall getestet.

## 7. Go-/No-Go-Kriterien

- [x] `python tests/run_checks.py` - alle neun Schritte grün (ohne AutoIt
      entfällt Au3Check)
- [x] `python scripts/check_public_hygiene.py` - 0 Fundstellen
- [x] Windows-Gate `python scripts/run_checks.py` - 5/5: Au3Check im
      Strict-Modus, Build x86 und x64, 8/8 Testskripte (2026-12-06 auf
      `48af386`: 28/28 Dateien clean, 0 Fundstellen)
- [x] `tests/test_dpi_scaling.au3` - gegen die Quellen vor E8 rot
      (`6878108`: 4 von 9 Checks), auf `48af386` grün (12 von 12)
- [ ] Abnahmetests A1 bis A12 in [ACCEPTANCE_TESTS.md](ACCEPTANCE_TESTS.md)
      manuell bestanden
- [ ] Verhaltenswechsel (4.4) und Altlasten (4.3) vom Produktleiter akzeptiert

## 8. Offene Posten für nächste Wellen

- Aufteilung der vier Dateien über 500 Zeilen (A1)
- Visualizer: Monitore an ihrer echten Position zeichnen (A10) - heute eine
  lückenlose Reihe, nur die Y-Position ist die von Windows. **Erledigt am
  6. Dezember 2026:** `_BuildVisualLayout()` (VisualizationLayout.au3) zeichnet
  die Monitore so, wie Windows sie anordnet; geprüft von
  `tests/test_visual_layout.au3` und vom Proof (`render-gap`, `render-stacked`)
- Entfernen des toten Codes (A3)
- Einheitliches Navigationsmodell für alle vier Richtungen (A5)
