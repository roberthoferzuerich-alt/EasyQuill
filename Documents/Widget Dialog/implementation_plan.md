# Implementierungsplan: Eigene Hintergrund-Widgets erstellen und anwenden

Wir implementieren ein Feature, mit dem Benutzer in den Einstellungen eigene "Hintergrund-Widgets" (Hintergrund-Designvorlagen) mit benutzerdefinierten Farben, Mustern (Linien, Karos, Punkte etc.) und stufenlos anpassbarer Deckkraft (per Schieberegler) erstellen können. Diese Vorlagen können danach in den Notiz-Editoren ausgewählt werden und passen das Aussehen der Notiz (auch auf der Startseite) an.

## Vorgeschlagene Änderungen

### 1. Datenbank-Erweiterung (NoteModel)
Wir erweitern die Klasse `NoteModel` in `lib/data/models/note_model.dart` um zwei neue optionale Felder:
- `String? backgroundPattern` (Wert kann sein: 'none', 'lines', 'grid', 'dots', 'music', 'cornell')
- `double? backgroundOpacity` (Wert zwischen 0.0 und 1.0)

Nach der Änderung führen wir den Code-Generator aus:
`dart run build_runner build --delete-conflicting-outputs`

### 2. Anpassung des Hintergrund-Painters (BackgroundPatternPainter)
Wir erweitern `BackgroundPatternPainter` in `lib/theme/background_pattern_painter.dart`:
- Ein neuer nullable Parameter `customOpacity` wird hinzugefügt.
- Wenn `customOpacity` gesetzt ist, wird dieser Wert als Deckkraft (`withOpacity`) für die gezeichneten Linien, Punkte oder Karos verwendet.

### 3. Neuer Bildschirm: `widget_screen.dart` [NEW]
Wir erstellen `lib/features/settings/screens/widget_screen.dart`:
- **Übersicht**: Listet alle selbst erstellen Vorlagen auf.
- **Speicherung**: Die Vorlagen werden als JSON in den `SharedPreferences` abgelegt (`custom_widget_backgrounds`).
- **Erstellung / Bearbeitung**:
  - Name der Vorlage (z.B. "Zartes Karo").
  - Hintergrundfarbe (Auswahl aus den Notizfarben).
  - Muster-Grafik (RadioButtons/Dropdown: Kein Muster, Linien, Karos, Punkte, Notenlinien, Cornell).
  - **Schieberegler für Deckkraft (Opacity)** (0.0 bis 1.0) mit einer **Live-Vorschau** der Karte, die sich beim Bewegen des Sliders anpasst.

### 4. Integration in den Notiz-Editor (EditorScreen)
Wir erweitern `lib/features/editor/screens/editor_screen.dart`:
- Im BottomSheet unter dem Reiter "Motive" laden wir die in den Einstellungen gespeicherten eigenen Widgets aus den `SharedPreferences` und zeigen sie als anwendbare Vorlagen an.
- Wird eine eigene Vorlage ausgewählt, werden `backgroundColor`, `backgroundPattern` und `backgroundOpacity` des `NoteModel` entsprechend gesetzt und gespeichert.
- Der `BackgroundPatternPainter` im Body verwendet diese Werte für die Anzeige.

### 5. Integration in den Markdown-Editor (MarkdownEditorScreen)
Wir erweitern `lib/features/editor/screens/markdown_editor_screen.dart`:
- Wir binden den `BackgroundPatternPainter` auch in den Markdown-Editor ein (um den Editor-Hintergrund zu zeichnen), falls das Notiz-Modell ein Muster definiert hat.
- Dies sorgt für ein einheitliches Erscheinungsbild über beide Editoren hinweg.

### 6. Integration in die Notiz-Karten (HomeScreen)
Wir erweitern `lib/features/home/screens/home_screen.dart`:
- Der `BackgroundPatternPainter` für die Notiz-Karten auf der Startseite (`_buildNoteCard`) liest nun ebenfalls `note.backgroundPattern` und `note.backgroundOpacity` aus, damit die Kacheln das selbst gestaltete Muster korrekt widerspiegeln.

### 7. Einstellungen-Bildschirm (SettingsScreen)
Wir fügen in `lib/features/settings/screens/settings_screen.dart` eine Kachel hinzu:
- **Titel**: "Hintergrund-Widgets"
- **Untertitel**: "Eigene Hintergrund-Vorlagen mit Mustern und Deckkraft erstellen"
- **Aktion**: Navigiert zum neuen `WidgetScreen`.

---

## Verzeichnisstruktur der geänderten Dateien

- [MODIFY] [note_model.dart](file:///c:/Users/rober/Flutter-Project/Work/easy_quill/lib/data/models/note_model.dart)
- [MODIFY] [background_pattern_painter.dart](file:///c:/Users/rober/Flutter-Project/Work/easy_quill/lib/theme/background_pattern_painter.dart)
- [NEW] [widget_screen.dart](file:///c:/Users/rober/Flutter-Project/Work/easy_quill/lib/features/settings/screens/widget_screen.dart)
- [MODIFY] [editor_screen.dart](file:///c:/Users/rober/Flutter-Project/Work/easy_quill/lib/features/editor/screens/editor_screen.dart)
- [MODIFY] [markdown_editor_screen.dart](file:///c:/Users/rober/Flutter-Project/Work/easy_quill/lib/features/editor/screens/markdown_editor_screen.dart)
- [MODIFY] [home_screen.dart](file:///c:/Users/rober/Flutter-Project/Work/easy_quill/lib/features/home/screens/home_screen.dart)
- [MODIFY] [settings_screen.dart](file:///c:/Users/rober/Flutter-Project/Work/easy_quill/lib/features/settings/screens/settings_screen.dart)

---

## Verifikationsplan

### Automatisierte Tests / Generierung
- `dart run build_runner build --delete-conflicting-outputs` ausführen.
- `flutter analyze` ausführen, um Syntax und Typen zu validieren.

### Manuelle Verifikation
1. **Neues Widget erstellen**: In den Einstellungen unter "Hintergrund-Widgets" ein neues Widget namens "Test-Stil" mit blauer Farbe, Karo-Muster und 0.45 Deckkraft anlegen.
2. **Editor testen**: Eine Notiz öffnen und über das Design-Menü den "Test-Stil" auswählen. Prüfen, ob der Hintergrund blau wird und die Karos mit 45% Deckkraft gezeichnet werden.
3. **Startseite prüfen**: Zurück zur Startseite navigieren und prüfen, ob die Notiz-Kacheln den ausgewählten Hintergrund-Stil (Farbe + Muster + Deckkraft) anzeigen.
