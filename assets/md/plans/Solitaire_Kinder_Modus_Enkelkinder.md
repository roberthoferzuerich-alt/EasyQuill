# Implementierung eines "Sehr einfach (Kinder)"-Modus für Enkelkinder

Dieser Plan beschreibt die Anpassung des Spiels, um den einfachen Modus noch zugänglicher zu machen und einen extrem kinderfreundlichen Modus ("Sehr einfach") einzuführen.

## User Review Required

> [!IMPORTANT]
> **Vorgeschlagene Regeln für den "Sehr einfach"-Kinder-Modus:**
> 1. **Alle 4 Asse auf den Zielstapeln:** Das Spiel startet direkt mit allen 4 Assen auf den Zielstapeln (Foundations).
> 2. **Alle Karten auf dem Spielfeld aufgedeckt:** Keine verdeckten Karten mehr auf dem Tableau – die Enkelkinder sehen sofort alle verdeckten Karten.
> 3. **Beliebige Karten auf freie Felder legen:** In leere Spalten dürfen nicht nur Könige, sondern **jede beliebige Karte** gelegt werden.
> 4. **1-Karte ziehen & unbegrenztes Neu Mischen:** Maximale Spielbarkeit ohne Einschränkungen.

## Proposed Changes

---

### [Models & Logic]

#### [MODIFY] [game_settings.dart](file:///c:/Users/rober/Flutter-Project/Work/solitaire/lib/models/game_settings.dart)
- Hinzufügen von `DifficultyLevel.veryEasy` ("Sehr einfach").
- Aktualisierung von `displayName`, `description` und Hilfsmethoden/Gettern:
  - `allowAnyCardOnEmptyTableau`: `true` für `veryEasy`.
  - `allTableauFaceUp`: `true` für `veryEasy`.
  - `preplaceAcesCount`: `4` für `veryEasy`, `2` für `easy`, `0` für `medium`/`hard`.

#### [MODIFY] [solitaire_provider.dart](file:///c:/Users/rober/Flutter-Project/Work/solitaire/lib/logic/solitaire_provider.dart)
- **Karten-Verteilung (`startNewGame`):**
  - Bei `veryEasy`: Alle 4 Asse zu Beginn direkt in die 4 Foundations legen.
  - Bei `veryEasy`: Alle ausgeteilten Tableau-Karten offen aufdecken (`isFaceUp = true`).
- **Zug-Validierung (`canMoveToTableau`):**
  - Bei `veryEasy`: Erlauben, dass jede beliebige Karte auf eine leere Spalte gelegt werden darf (statt nur Könige).

---

### [User Interface]

#### [MODIFY] [settings_dialog.dart](file:///c:/Users/rober/Flutter-Project/Work/solitaire/lib/ui/widgets/settings_dialog.dart)
- Überarbeitung der Schwierigkeitsgrad-Auswahl:
  - Verwendung eines `Wrap`-Layouts oder eines übersichtlichen 2-spaltigen Rasters für die 4 Stufen (`Sehr einfach`, `Einfach`, `Mittel`, `Schwer`), damit auf allen Bildschirmen die Beschriftung perfekt passt.

---

### [Dokumentation & Tests]

#### [MODIFY] [user_documentation.md](file:///c:/Users/rober/Flutter-Project/Work/solitaire/documentation/md/user_documentation.md)
- Aktualisierung der Tabelle der Schwierigkeitsgrade in der Anleitung um die Stufe 🟢 **Sehr einfach (Kinder-Modus)**.

#### [MODIFY] [solitaire_logic_test.dart](file:///c:/Users/rober/Flutter-Project/Work/solitaire/test/solitaire_logic_test.dart)
- Neue Unit-Tests für `veryEasy`:
  - Überprüfen, dass 4 Asse in den Zielstapeln liegen.
  - Überprüfen, dass alle Tableau-Karten aufgedeckt sind.
  - Überprüfen, dass jede Karte auf eine leere Tableau-Spalte verschoben werden kann.

## Verification Plan

### Automated Tests
- Ausführen der Flutter-Tests mit `flutter test test/solitaire_logic_test.dart`.

### Manual Verification
- Starten eines neuen Spiels im Modus "Sehr einfach" und Testen der Ass-Verteilung, der offenen Karten und der Bewegung von beliebigen Karten auf leere Spalten.
