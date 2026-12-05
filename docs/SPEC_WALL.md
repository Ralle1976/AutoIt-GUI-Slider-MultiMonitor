# Spezifikationswand (SPEC_WALL)

Verbindliche Spezifikation des nächsten Pflicht-Meilensteins **Public-main Go**
(Konsolidierung des Stands auf `main`): Zielbild, Benchmark, EGM-Audit,
Umsetzung und die Kriterien für das Go.

| | |
| --- | --- |
| Audit-Stand | `c23908b` – Wave 2 (`_SliderSystem_*`-Fassade, `SYM003`, Windows-Gate 5/5) |
| Audit-Datum | 2026-12-06 |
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
| A8 | `tests/tools/test_source_guards.py` (484 Zeilen) liegt nahe am Limit | Aufteilung beim nächsten Anlass |
| A9 | `_FastMoveToMonitor()`, `_SmartMoveToMonitor()`, `_AnimatedMoveToMonitor()` setzen den Parkzustand zurück, aber nicht `$g_bParkedPosValid` | Harmlos: das nächste Ausfahren überschreibt die gemerkte Position, weil das Fenster eingefahren ist |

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
| AutoIt-Tests | `tests/assert.au3` (Harness), `tests/test_slide_geometry.au3`, `tests/test_slide_lifecycle.au3`, `tests/test_slider_facade.au3`; im Komplett-Gate: 7 Testskripte |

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

- "Das Windows-Gate lief auf diesem Stand noch nicht." Richtig - deshalb ist
  es Go-Kriterium, nicht Behauptung.
- "Nutzer vermissen das automatische Einholen." Es gab keins, das funktionierte;
  die Rückholwege sind dokumentiert und getestet.
- "Beim Abziehen des Monitors verschwindet das Fenster." Es gilt dann als
  verloren und wird zentriert; für das Parken an der gemeinsamen Kante ist
  der Gegenfall getestet.

## 7. Go-/No-Go-Kriterien

- [ ] `python tests/run_checks.py` - alle 8 Offline-Checks grün
- [ ] `python scripts/check_public_hygiene.py` - 0 Fundstellen
- [ ] Windows-Gate `python scripts/run_checks.py` - 5/5: Au3Check im
      Strict-Modus, Build x86 und x64, 7/7 Testskripte
- [ ] Abnahmetests A1 bis A10 in [ACCEPTANCE_TESTS.md](ACCEPTANCE_TESTS.md)
      manuell bestanden
- [ ] Verhaltenswechsel (4.4) und Altlasten (4.3) vom Produktleiter akzeptiert

## 8. Offene Posten für nächste Wellen

- Aufteilung der vier Dateien über 500 Zeilen (A1) und von
  `test_source_guards.py` (A8)
- Auflösung des doppelten Konfigurationssystems (A4) und Abgleich der
  Beispiel-INI
- Entfernen des toten Codes (A3)
- Einheitliches Navigationsmodell für alle vier Richtungen (A5)
