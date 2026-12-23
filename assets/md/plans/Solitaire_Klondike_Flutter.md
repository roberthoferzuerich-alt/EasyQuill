# Implementation Plan - Klondike Solitaire Flutter Application

Eine kinderfreundliche, intuitiv bedienbare und sauber strukturierte Flutter-Anwendung für Klondike Solitaire (Clean Architecture, Provider, SQLite-Speicherung, Drag & Drop + Auto-Move).

## User Review Required

> [!IMPORTANT]
> - **State Management**: Es wird `provider` (mit `ChangeNotifier`) verwendet. Dies bietet eine exzellente Trennung von UI und Business-Logik und ist hochperformant.
> - **Lokale Datenbank**: Wir nutzen `sqflite` (mit `sqflite_common_ffi` zur Desktop/Windows-Unterstützung), um den kompletten Zustand aller Stapel sowie die Statistiken dauerhaft zu speichern.
> - **Plattformunterstützung**: Funktioniert nahtlos unter Windows, Android und iOS.

---

## Architecture & File Structure

```
lib/
├── main.dart                      # App-Einstiegspunkt, MultiProvider & Dark/Green Felt Theme
├── models/
│   ├── card_model.dart            # Suit, Rank, PlayingCard (JSON Serialize/Deserialize)
│   └── game_stats.dart            # Statistiken (Züge, Zeit, Siege)
├── services/
│   └── database_service.dart      # SQLite Persistenz (Speichern/Laden von Spielstand & Stats)
├── logic/
│   └── solitaire_provider.dart    # Spiellogik (Klondike Rules, Auto-Move, Drag-Drop, Timer, Undo)
├── ui/
│   ├── theme/
│   │   └── app_theme.dart         # Kinderfreundliche Farben, Grüner Filz-Hintergrund, Karten-Styles
│   ├── widgets/
│   │   ├── playing_card_widget.dart # Großzügiges, gut lesbares Kartendesign & Flip-Animationen
│   │   ├── card_column_widget.dart  # Tableau-Stapel mit DragTarget & Draggable für Kartenstapel
│   │   ├── stock_waste_widget.dart  # Talon-Geber und Ablagestapel
│   │   ├── foundation_widget.dart   # Zielstapel (Ass bis König)
│   │   └── stats_dialog.dart        # Statistik-Modal
│   └── screens/
│       └── solitaire_screen.dart    # Hauptspielfeld Layout mit Header, Board & Konfetti
```

---

## Proposed Changes

### Configuration & Package Setup
#### [MODIFY] [pubspec.yaml](file:///c:/Users/rober/Flutter-Project/Work/solitaire/pubspec.yaml)
- Hinzufügen von `provider`, `sqflite`, `sqflite_common_ffi`, `path`, `path_provider`, `confetti`.

### Models Layer
#### [NEW] [card_model.dart](file:///c:/Users/rober/Flutter-Project/Work/solitaire/lib/models/card_model.dart)
- Definition von `Suit` (Herz, Karo, Pik, Kreuz mit Farben/Symbolen) und `Rank` (1-13).
- `PlayingCard` Datenmodell mit Feldern (`id`, `suit`, `rank`, `isFaceUp`), Helfermethoden (`isRed`, `isBlack`) und JSON-Konvertierung für die Datenbank.

#### [NEW] [game_stats.dart](file:///c:/Users/rober/Flutter-Project/Work/solitaire/lib/models/game_stats.dart)
- Datenmodell für Statistiken (`moves`, `elapsedSeconds`, `gamesWon`, `gamesPlayed`).

### Service Layer
#### [NEW] [database_service.dart](file:///c:/Users/rober/Flutter-Project/Work/solitaire/lib/services/database_service.dart)
- SQLite Datenbank-Manager für `game_state` und `game_stats`.
- Automatische Initialisierung für Mobile & Windows Desktop (`sqflite_common_ffi`).
- Methoden `saveGameState()`, `loadGameState()`, `clearGameState()`, `saveStats()`, `loadStats()`.

### Business Logic & State Management
#### [NEW] [solitaire_provider.dart](file:///c:/Users/rober/Flutter-Project/Work/solitaire/lib/logic/solitaire_provider.dart)
- Verwaltet `Stock`, `Waste`, `4 Foundations`, `7 Tableaus`, Züge-Zähler, Timer, und Historie (Undo).
- Implements Klondike Rules:
  - Talon ziehen / zurücksetzen.
  - Karten verschieben zwischen Tableau, Foundation, Waste.
  - Gültigkeitsprüfung (Farbenwechsel + absteigender Wert im Tableau; gleiche Farbe + aufsteigend in Foundation).
  - Auto-Move bei Antippen (Tap).
  - Automatische Überprüfung auf Siegbedingungen & Konfetti-Trigger.
  - Automatische Speicherung des Zustands nach jedem Zug.

### UI Layer & Styling
#### [NEW] [app_theme.dart](file:///c:/Users/rober/Flutter-Project/Work/solitaire/lib/ui/theme/app_theme.dart)
- Farbschema mit klassisch grünem Filz-Hintergrund, abgerundeten Karten und hoher Lesbarkeit für Kinder.

#### [NEW] [playing_card_widget.dart](file:///c:/Users/rober/Flutter-Project/Work/solitaire/lib/ui/widgets/playing_card_widget.dart)
- Rendering-Komponente für einzelne Karten und Stapel mit kinderfreundlicher Typografie und klaren Symbolen.

#### [NEW] [card_column_widget.dart](file:///c:/Users/rober/Flutter-Project/Work/solitaire/lib/ui/widgets/card_column_widget.dart)
- Interaktiver Tableau-Stapel mit `Draggable` (unterstützt Ziehen ganzer Teil-Stapel) und `DragTarget`.

#### [NEW] [stock_waste_widget.dart](file:///c:/Users/rober/Flutter-Project/Work/solitaire/lib/ui/widgets/stock_waste_widget.dart)
- Visualisierung von Talon und Waste mit Tap-Interaktion.

#### [NEW] [foundation_widget.dart](file:///c:/Users/rober/Flutter-Project/Work/solitaire/lib/ui/widgets/foundation_widget.dart)
- Zielstapel-Felder mit Geister-Symbolen (Herz, Karo, Pik, Kreuz) und `DragTarget`.

#### [NEW] [stats_dialog.dart](file:///c:/Users/rober/Flutter-Project/Work/solitaire/lib/ui/widgets/stats_dialog.dart)
- Übersichtliches Statistik-Modal.

#### [NEW] [solitaire_screen.dart](file:///c:/Users/rober/Flutter-Project/Work/solitaire/lib/ui/screens/solitaire_screen.dart)
- Hauptbildschirm mit responsivem Layout, Header-Navigation (Neues Spiel, Undo, Zeit, Züge, Stats) und Konfetti-Effekt bei Sieg.

#### [NEW] [main.dart](file:///c:/Users/rober/Flutter-Project/Work/solitaire/lib/main.dart)
- Initialisierung von FFI/SQLite, `ChangeNotifierProvider` Bereitstellung und App-Start.

---

## Verification Plan

### Automated Tests
- `flutter pub get` zur Paketinstallation.
- `flutter analyze` zur Validierung der Dart-Syntax und Clean Code Richtlinien.
- Run unit test for logic (`solitaire_provider_test.dart`): Test deck shuffling, move validation, foundation acceptance, auto-move logic.

### Manual Verification
- **Spiellogik**: Überprüfen aller Klondike-Regeln (Karten ziehen, alternierende Farben im Tableau, aufsteigende Zielstapel).
- **Interaktivität**: Drag & Drop einzelner Karten sowie ganzer Stapel; Antippen für Auto-Move.
- **Persistenz**: Beenden und Neustarten der App – der Spielstand muss exakt wiederhergestellt werden. Button "Neues Spiel" setzt den Stand korrekt zurück.
- **Visuals**: Flüssige Visualisierung, gutes Scaling, Konfetti bei Sieg.
