# Implementation Plan: Minesweeper Pro (Flutter & sqflite Ecosystem)

Detaillierter Entwurf und technischer Bauplan für die Flutter-App **Minesweeper Pro**, basierend auf den Spezifikationen und dem verfeinerten visuellen Design von `image_0.png`.

![Minesweeper Pro Design & Architecture Overview](file:///C:/Users/rober/.gemini/antigravity-ide/brain/0b24c6d2-4a72-446f-a9e6-e206ea1a3449/minesweeper_pro_overview_1785335145362.png)

---

## User Review Required

> [!IMPORTANT]
> **sqflite auf Windows / Multiplatform Standard**:
> Da Flutter auf Windows entwickelt/ausgeführt wird, wird neben `sqflite` auch `sqflite_common_ffi` integriert, damit die SQLite-Datenbank sowohl auf Mobilgeräten (Android/iOS) als auch auf Desktop-Plattformen (Windows) nahtlos funktioniert.

> [!NOTE]
> **Performance bei großen Spielfeldern**:
> Beim Schwer-Modus (30x16 = 480 Zellen) wird das Spielfeld mit interaktivem Pan & Zoom (über `InteractiveViewer`) rendert, um optimale Lesbarkeit und Touch-Bedienung zu gewährleisten.

---

## Detaillierte Spezifikation der Komponenten

### A. Hauptmenü-Bildschirm (Verfeinerung von image_0.png)
- **Farbpalette & Ästhetik**: Warmes Mokka- / Taupe-Grau (`#6D655F`, `#8C827A`, `#F0EAE4`) mit weichen Elevation-Schatten und sauberer `Montserrat` Typografie.
- **Herausforderungs-Kacheln**: 3 obere Flat-3D-Kacheln (Krone: *Daily Challenge*, Trophäe: *Detonation*, Medaille: *Tutorial*) mit Material-Ripple-Buttons ("Play").
- **Aktions-Buttons**: Abgerundete Material-3-Buttons für `NEW GAME` und `CONTINUE` (deaktiviert, wenn kein aktiver Spielstand existiert). Darunter ein kompakter `Schwierigkeit / Konfiguration` Button.
- **Fortschritts-Kacheln (Themen-Freischaltung)**: 3 untere Kacheln mit Schloss-Icons, Fortschrittsbalken und Zähler ("Win 5 / 10 / 15 games to unlock themes").

### B. Neues-Spiel-Konfigurations-Dialog (Modal)
- Modaler Dialog mit Auswahl von:
  - **Presets**: Leicht (9x9, 10 Minen), Mittel (16x16, 40 Minen), Schwer (30x16, 99 Minen).
  - **Custom Mode**: Schieberegler für Breite (5–30), Höhe (5–30) und Minen-Anzahl (1 bis maximal width * height - 9).
  - Primary Action Button: "Spiel Starten".

### C. Spielbildschirm (Minefield GridView & Persistence)
- Rendered als flexibles `GridView` mit interaktivem Zoom & Pan.
- **First-Click-Safety**: Der erste Klick generiert das Minenfeld so, dass die angeklickte Zelle und ihre Nachbarn garantiert minenfrei sind.
- **Spiellogik**: Auto-Expose (Flood Fill) für 0-Nachbar-Zellen, Flaggen-Modus per Toggle oder Long-Press.
- **sqflite Auto-Persistence**: Bei `AppLifecycleState.paused` / `inactive` oder Verlassen des Bildschirms wird der exakte Zustand (Zellstatus, Timer, verbleibende Minen) als JSON serialisiert und in der `games`-Tabelle gespeichert.

---

## D. Datenbank-Schema-Spezifikation (sqflite)

```sql
-- 1. Speicherstände (Aktives/Pausiertes Spiel)
CREATE TABLE games (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  difficulty TEXT NOT NULL,
  width INTEGER NOT NULL,
  height INTEGER NOT NULL,
  mines_total INTEGER NOT NULL,
  mines_left INTEGER NOT NULL,
  timer INTEGER NOT NULL,
  cells_data TEXT NOT NULL, -- JSON String der List<CellModel>
  last_played TEXT NOT NULL
);

-- 2. Bestzeiten & Highscores
CREATE TABLE highscores (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  difficulty TEXT NOT NULL,
  time INTEGER NOT NULL,
  date TEXT NOT NULL
);

-- 3. Erfolge & Themen-Fortschritt
CREATE TABLE achievements (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL UNIQUE,
  completed INTEGER NOT NULL DEFAULT 0,
  current_value INTEGER NOT NULL DEFAULT 0
);

-- 4. Einstellungen
CREATE TABLE settings (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  theme TEXT NOT NULL DEFAULT 'classic',
  haptic_feedback INTEGER NOT NULL DEFAULT 1
);
```

---

## E. Anwendungs-Logik-Flow (Dart)

```mermaid
flowchart TD
    A[App-Start] --> B[sqflite init Database & Tables]
    B --> C[Lade unvollendetes Spiel aus 'games']
    B --> D[Lade Achievements & Highscores]
    C --> E[Hauptmenü anzeigen]
    
    E -->|Klick 'CONTINUE'| F[Lade cells_data JSON -> GameState restore]
    E -->|Klick 'NEW GAME' / 'Schwierigkeit'| G[Öffne Konfigurations-Dialog]
    
    G -->|Optionen wählen & Starten| H[Neues Spielfeld initialisieren]
    H --> I[Erstelle/Überschreibe Eintrag in 'games']
    
    F --> J[Spielbildschirm / Minefield]
    I --> J
    
    J -->|Interaktion: Klick / Flagge| K[Grid & Timer aktualisieren]
    J -->|App Pause / Home-Button| L[Serialisiere Grid -> UPDATE 'games']
    
    K -->|Minenfeld gelöst - SIEG| M[DELETE 'games' -> INSERT 'highscores' -> UPDATE 'achievements']
    K -->|Mine getroffen - NIEDERLAGE| N[DELETE 'games' -> UPDATE 'achievements']
    
    M --> O[Sieg-Dialog anzeigen -> zurück zum Menü]
    N --> P[Niederlage-Dialog anzeigen -> zurück zum Menü]
```

---

## Proposed Changes

### Dependencies & Setup

#### [MODIFY] [pubspec.yaml](file:///c:/Users/rober/Flutter-Project/Work/minesweeper/pubspec.yaml)
- Hinzufügen von `sqflite`, `sqflite_common_ffi`, `path`, `path_provider`, `google_fonts`.

---

### Data Models & Database

#### [NEW] [cell_model.dart](file:///c:/Users/rober/Flutter-Project/Work/minesweeper/lib/models/cell_model.dart)
- Datenmodell für eine einzelne Zelle (`isMine`, `isRevealed`, `isFlagged`, `adjacentMines`). JSON-Serialisierung `toMap()` und `fromMap()`.

#### [NEW] [game_state_model.dart](file:///c:/Users/rober/Flutter-Project/Work/minesweeper/lib/models/game_state_model.dart)
- Datenmodell für den gesamten Spielzustand (`id`, `difficulty`, `width`, `height`, `minesTotal`, `minesLeft`, `timer`, `cells`, `lastPlayed`).

#### [NEW] [highscore_model.dart](file:///c:/Users/rober/Flutter-Project/Work/minesweeper/lib/models/highscore_model.dart)
- Modell für Highscores.

#### [NEW] [achievement_model.dart](file:///c:/Users/rober/Flutter-Project/Work/minesweeper/lib/models/achievement_model.dart)
- Modell für Erfolge und Themen-Freischaltungen.

#### [NEW] [db_helper.dart](file:///c:/Users/rober/Flutter-Project/Work/minesweeper/lib/database/db_helper.dart)
- Singleton-Verwalter der `sqflite`-Datenbank mit Methoden zum Erstellen der Tabellen, Speichern/Laden/Löschen von `games`, Einfügen von `highscores` und Verwalten von `achievements`.

---

### Engine & Theme

#### [NEW] [minesweeper_engine.dart](file:///c:/Users/rober/Flutter-Project/Work/minesweeper/lib/engine/minesweeper_engine.dart)
- Logik-Engine für Minenfeld-Generierung, First-Click-Safety, Flood-Fill, Flaggen-Toggling und Gewinn/Verlust-Prüfung.

#### [NEW] [app_theme.dart](file:///c:/Users/rober/Flutter-Project/Work/minesweeper/lib/theme/app_theme.dart)
- Verfeinertes Farbschema (Erd- & Grautöne) basierend auf `image_0.png`, Material 3 Styling, abgerundete Ecken und Google Fonts (Montserrat / Open Sans).

---

### UI Components & Screens

#### [NEW] [main_menu_screen.dart](file:///c:/Users/rober/Flutter-Project/Work/minesweeper/lib/ui/main_menu_screen.dart)
- Verfeinertes Hauptmenü mit Titel, Challenge-Kacheln, Action-Buttons ("NEW GAME", "CONTINUE", "Schwierigkeit"), und den 3 Fortschritts-Kacheln.

#### [NEW] [new_game_dialog.dart](file:///c:/Users/rober/Flutter-Project/Work/minesweeper/lib/ui/new_game_dialog.dart)
- Dialogfeld für die Spielkonfiguration (Presets + Custom Size/Mines Sliders).

#### [NEW] [highscore_dialog.dart](file:///c:/Users/rober/Flutter-Project/Work/minesweeper/lib/ui/highscore_dialog.dart)
- Highscore-Dialog mit Tabs für Leicht, Mittel und Schwer.

#### [NEW] [game_screen.dart](file:///c:/Users/rober/Flutter-Project/Work/minesweeper/lib/ui/game_screen.dart)
- Interaktiver Spielbildschirm mit Header (Timer, Verbleibende Minen, Reset-Smiley/Icon), Flag-Toggle-Modus und `GridView`. Automatische Auto-Speicherung über `WidgetsBindingObserver`.

#### [MODIFY] [main.dart](file:///c:/Users/rober/Flutter-Project/Work/minesweeper/lib/main.dart)
- App-Einstiegspunkt mit Datenbank-Initialisierung (`sqflite_ffi` für Desktop-Kompatibilität) und Theme-Setup.

---

## Verification Plan

### Automated Tests
- Integrationstests & Unit-Tests für `minesweeper_engine.dart` und `db_helper.dart`:
  - Testen der JSON-Serialisierung und Deserialisierung von Spielfeldern.
  - Testen von First-Click-Safety und Flood-Fill.
  - Ausführen per:
    ```bash
    flutter test
    ```

### Manual Verification
- Starten der App im Entwicklungsmodus:
  ```bash
  flutter run -d windows
  ```
- Überprüfung des Hauptmenü-Designs gegen `image_0.png`.
- Ausführen eines Spiels, Pausieren/Schließen des Fensters und Fortsetzen per `CONTINUE`.
- Erreichen von Siegen zum Testen der Highscores und Freischalt-Fortschrittsbalken.
