# Implementierungsplan: Tour-Speicherung & Historie, Höhenprofil / Statistiken & Karte Offline Speichern

In diesem Ausbauschritt erweitern wir die Bergpfad-App um drei zentrale Outdoor- & Hiking-Features:
1. **Tour-Speicherung & Historie:** Vollständiges Persistieren aufgezeichneter Touren in SQLite, Anzeige aller aufgezeichneten Touren in der Touren-Übersicht inklusive Detailansicht, Karten-Vorschau, löschen und GPX-Export/Teilen.
2. **Höhenprofil & Detaillierte Statistiken:** Ein interaktives, visuelles Höhenprofil (Elevation Chart) mit Verlaufsgrafik (Höhe über Distanz/Zeit), Min/Max-Höhenpunkten sowie vertieften Statistiken (Pace, Aufstiegs-/Abstiegsraten, Durchschnittsgeschwindigkeit).
3. **Karte Offline Speichern (Offline Tile Management):** Ein Kacheldownloader & Offline-Kachel-Cache für ausgewählte Regionen/Ausschnitte, inklusive Download-Fortschrittsanzeige und automatischer Nutzung lokaler Kacheln ohne Internetverbindung.

---

## Proposed Changes

### Database & Tracking Domain

#### [MODIFY] [`db_helper.dart`](file:///c:/Users/rober/Flutter-Project/Work/bergpfad/lib/features/tracking/data/db_helper.dart)
- Erweitern des SQLite-Schemas um detaillierte Trackpunkt-Daten (Höhe, Timestamp, Speed) und Meta-Statistiken (Abstieg, Max. Höhe, Ø Geschw.).
- Hinzufügen von CRUD-Methoden: `deleteTour(id)`, `getTourById(id)`, `clearAllTours()`.

#### [NEW] [`saved_tour_model.dart`](file:///c:/Users/rober/Flutter-Project/Work/bergpfad/lib/features/tracking/models/saved_tour_model.dart)
- Datenmodell `SavedTour` zurRepräsentation einer abgespeicherten Tour mit ID, Titel, Datum, Dauer, Distanz, Höhengewinn/Höhenverlust, Max/Min-Höhe, Durchschnittsgeschwindigkeit, GPX-Daten und Liste von Positions-/Höhenpunkten.

#### [NEW] [`saved_tours_provider.dart`](file:///c:/Users/rober/Flutter-Project/Work/bergpfad/lib/features/tracking/providers/saved_tours_provider.dart)
- Riverpod `StateNotifierProvider` für das automatische Laden, Hinzufügen, Aktualisieren und Löschen von Touren aus der Datenbank.

---

### Höhenprofil & Statistiken (UI / Widgets)

#### [NEW] [`elevation_profile_chart.dart`](file:///c:/Users/rober/Flutter-Project/Work/bergpfad/lib/features/tracking/presentation/widgets/elevation_profile_chart.dart)
- Wiederverwendbares, performantes `CustomPainter`-Widget zur Darstellung des Höhenprofils.
- Zeigt Höhenmeter über der Wegstrecke (m/km) an, inklusive Farbverläufen (Alpine Green/Blue), Min/Max-Markierungen und Interaktivität per Touch/Hover.

#### [NEW] [`tour_detail_screen.dart`](file:///c:/Users/rober/Flutter-Project/Work/bergpfad/lib/features/tours/presentation/tour_detail_screen.dart)
- Detailansicht für eine gespeicherte Tour:
  - Karte mit kompletter Polyline-Routenansicht und Start-/Zielmarkierung.
  - Statistiken-Grid (Distanz, Gesamtdauer, Aufstieg, Abstieg, Max. Seehöhe, Ø Tempo).
  - Integriertes interaktives Höhenprofil-Diagramm.
  - Export-Button (GPX-Datei teilen) & Löschen-Button.

#### [MODIFY] [`tours_screen.dart`](file:///c:/Users/rober/Flutter-Project/Work/bergpfad/lib/features/tours/presentation/tours_screen.dart)
- Integration von zwei Tabs / Segmenten:
  1. **Aufgezeichnete Touren** (aus der SQLite-Datenbank geladen mit Live-Updates).
  2. **Empfohlene Routen** (Beispiel-Vorschläge wie Uetliberg Albis-Gratweg).

#### [MODIFY] [`start_tour_bar.dart`](file:///c:/Users/rober/Flutter-Project/Work/bergpfad/lib/features/map/presentation/widgets/start_tour_bar.dart)
- Möglichkeit bieten, beim Live-Tracking das aktuelle Höhenprofil in einem BottomSheet aufzurufen.

---

### Karte Offline Speichern (Offline Maps)

#### [NEW] [`offline_map_service.dart`](file:///c:/Users/rober/Flutter-Project/Work/bergpfad/lib/features/map/data/offline_map_service.dart)
- Kachel-Manager zur Berechnung von Tile-Koordinaten `(x, y, z)` für einen gewählten Kartenausschnitt (BoundingBox) über mehrere Zoom-Stufen (z.B. Zoom 12 bis 16).
- Speicherung heruntergeladener PNG-Tiles im lokalen App-Verzeichnis (`path_provider`).
- Ermittlung des verwendeten Speicherplatzes.

#### [NEW] [`offline_map_dialog.dart`](file:///c:/Users/rober/Flutter-Project/Work/bergpfad/lib/features/map/presentation/widgets/offline_map_dialog.dart)
- Dialog / BottomSheet zur Konfiguration des Kartendownloads (Radius z.B. 2 km, 5 km, 10 km oder aktueller Bildschirmausschnitt).
- Fortschrittsbalken mit Angabe geladener Tiles (z.B. "128 / 340 Kacheln heruntergeladen...").

#### [MODIFY] [`floating_controls_stack.dart`](file:///c:/Users/rober/Flutter-Project/Work/bergpfad/lib/features/map/presentation/widgets/floating_controls_stack.dart)
- Verknüpfung der Option "Offline-Karte für Bereich herunterladen" im Context-Menü mit `OfflineMapDialog`.

---

## Verification Plan

### Automated Tests & Code Analysis
- Ausführen des Flutter Analyzers zur Prüfung auf Syntax- oder Typfehler:
  ```powershell
  flutter analyze
  ```

### Manual Verification
1. **Tracking & Tour speichern:**
   - Tracking auf der Karte starten, einige Punkte aufzeichnen/simulieren, Tracking beenden.
   - Verifizieren, dass die Tour in der Datenbank abgelegt wird und im Tab "Meine Aufgezeichneten Touren" erscheint.
2. **Detailansicht & Höhenprofil:**
   - Aufgezeichnete Tour in der Touren-Historie anklicken.
   - Überprüfen, ob Karte, Polyline, Statistiken und das Höhenprofil-Diagramm korrekt gerendert werden.
3. **Offline Kartendownload:**
   - Im Kartenscreen Kontext-Menü "Offline-Karte herunterladen" öffnen.
   - Herunterladen starten und Fortschritt prüfen.
