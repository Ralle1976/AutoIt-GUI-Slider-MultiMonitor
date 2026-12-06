# Windows 11 Style Visualizer - Implementierung

Dieses Blatt beschreibt, was der Visualizer zeichnet und warum es so
aussieht. Die Einordnung der Module steht in [ARCHITECTURE.md](ARCHITECTURE.md),
die Bilder des gezeichneten Panels in [screenshots/](screenshots/).

## Was der Visualizer zeigt

Ein Fenster ohne Titelleiste, immer im Vordergrund, unten rechts. Es rechnet in
einem festen Layout von 600 × 400 Einheiten und trägt die Anzeigeskalierung
des Monitors - die Farben sind die der Windows 11 Anzeigeeinstellungen:

- **Titel** "Anzeigeeinstellungen", Untertitel "Monitor-Layout", rechts der
  Info-Button.
- **Die Karte**: jeder Monitor als abgerundetes Rechteck, so angeordnet wie
  Windows ihn hinlegt - ein gemeinsamer Faktor für alle, Lücken, Stapel und
  negative Koordinaten bleiben erhalten. Der aktive Monitor ist dunkler blau,
  der unter der Maus ein Stück heller. Alle Schatten entstehen zuerst: Monitor
  für Monitor gezeichnet lag der Schatten eines späteren als Streifen auf dem
  Nachbarn.
- **Die Nummer** jedes Monitors, groß und weiß, oben links in seinem Rechteck.
  In der Mitte stand sie genau dort, wo der Marker eines zentrierten Fensters
  liegt. Nimmt das Fenster ihre Ecke ein, wird sie an seinem Rechteck
  ausgeschnitten - durch den halbtransparenten Marker sähe man sie sonst.
- **Der Marker des Slider-Fensters**: grün umrandet, solange das Fenster im
  Monitor liegt. Ausgefahren sitzt er orange an der Kante, an der das Fenster
  parkt, mit einem gelben Streifen für den Rand, der sichtbar bleibt. Der
  Marker verlässt sein Rechteck nie - außerhalb war nicht zu sehen, zu welchem
  Monitor er gehört.
- **Hinweiszeile und Legende**: was die Farben bedeuten, darunter Nummer,
  Auflösung und Skalierung jedes Monitors in drei Spalten, der aktive Monitor
  in fett. Die Skalierung ist Beschriftung und geht nicht in die Geometrie ein.

## Bedienung

- **Klick auf einen Monitor** macht ihn zum aktiven Monitor.
- **Die Maus über einem Monitor** hebt ihn hervor.
- **Der Info-Button** öffnet einen Dialog mit den Daten, mit denen der Slider
  arbeitet: Monitore mit Position, aktiver Monitor, Zustand und Modus.

## Anzeigeskalierung

Das Layout ist fest, der Monitor aber nicht. GDI+ rechnet eine Schrift in
Punkt über das DPI des Prozesses um - in einem DPI-aware Prozess war bei
200 % jeder Text doppelt so groß wie sein Platz: Der Titel lief oben über,
die Legende unten weg. Deshalb:

- Schriften entstehen in Pixeln (`GdipCreateFont`, Einheit Pixel) statt in
  Punkt: `_CreateVisualizerFont()`.
- Fenster und Bild messen `Layout × Faktor`. Der Faktor ist die
  Anzeigeskalierung des primären Monitors (`$g_fVisFactor`, 1,0 bis 5,0).
- Eine Welt-Transformation streckt das Gezeichnete auf das Bild. Das Zeichnen
  bleibt in den Einheiten des Layouts.
- Die Fensternachrichten der Maus zählen in Pixeln des Fensters; die Handler
  rechnen sie mit `_VisUnits()` zurück.

Bei 100 % ist das Bild damit pixelgleich mit dem Layout, bei 200 % misst es
1200 × 800 Pixel, und die Texte passen in ihre Zeilen wie bei 100 %.

## Wie es geprüft wird

`tests/capture_proof.au3` zeichnet zehn Desk-Layouts aus Synthetic-Daten und
drei davon noch einmal bei erzwungenen 200 %, `tests/capture_proof.au3 live`
den echten Desk mit dem Fenster, gefahren über die öffentliche API. Beide lesen
den Backbuffer Pixel für Pixel (Farbe jedes Monitors, Marker des Fensters,
Lücken und Naht), messen die Texte mit den Schriften des Visualizers gegen ihre
Zeilen und schreiben die Bilder nach `tests/output/proof/`. Dazu halten
Quell-Guards (`tests/tools/test_visualizer_guards.py`) fest, was nicht
zurückkommen soll: Schriften in Punkt, eine Nummer in der Mitte, Mauskoordinaten
ohne Umrechnung.

## Code-Struktur

| Datei | Inhalt |
| --- | --- |
| `src/modules/VisualizationLayout.au3` | Geometrie: Faktor, Rechtecke, Hit-Test, Marker, sichtbarer Rand |
| `src/modules/VisualizationDraw.au3` | GDI+: Titel, Karte, Nummern, Marker, Legende, Info-Button |
| `src/modules/Visualization.au3` | Lebenszyklus, Faktor, Fensternachrichten, Info-Dialog |
