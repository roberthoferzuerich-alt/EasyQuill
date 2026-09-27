# Walkthrough: Neue Settings-Gruppe "Benutzerdefiniert" und Integration

Ich habe die neue Einstellungen-Gruppe **„Benutzerdefiniert“** am Ende der Einstellungen-Liste hinzugefügt und alle vier Optionen voll funktionsfähig im Code integriert.

---

## Änderungen

### 1. Dynamisches App-Theme
* **Datei:** [lib/main.dart](file:///c:/Users/rober/Flutter-Project/Work/easy_quill/lib/main.dart)
* **Änderung:** Hinzufügen des globalen `themeColorNotifier` und des Farb-Mappers `getColorFromName(String name)`. In `MaterialApp` wird der Builder nun über `ValueListenableBuilder<Color>` gesteuert, um Accent-Farben live zu wechseln.

### 2. Einstellungsseite erweitert
* **Datei:** [lib/features/settings/screens/settings_screen.dart](file:///c:/Users/rober/Flutter-Project/Work/easy_quill/lib/features/settings/screens/settings_screen.dart)
* **Änderung:** Integration der Statusvariablen und SharedPreferences-Lader für die 4 neuen Einstellungen. Am Ende der Liste wurde das neue Design für die Gruppe **Benutzerdefiniert** mit 4 Dropdowns hinzugefügt:
  1. *Bearbeitungseinstellungen* (Standard-Schriftart für neue Notizen)
  2. *Erscheinungsbild* (Dynamisches Design/Accent-Farbe der App)
  3. *Datumsformat* (Formatierung des Erinnerungsdatums)
  4. *Start der Woche* (Erster Wochentag im Kalender)

### 3. Editor Standard-Schriftart
* **Datei:** [lib/features/editor/screens/editor_screen.dart](file:///c:/Users/rober/Flutter-Project/Work/easy_quill/lib/features/editor/screens/editor_screen.dart)
* **Änderung:** Neue Notizen laden beim Start die unter `defaultFontFamily` gespeicherte Standard-Schriftart aus SharedPreferences.

### 4. Dynamisches Datumsformat für Erinnerungen
* **Datei:** [lib/features/home/screens/home_screen.dart](file:///c:/Users/rober/Flutter-Project/Work/easy_quill/lib/features/home/screens/home_screen.dart)
* **Änderung:** Hinzufügen der Formatierungsmethode `_formatReminderDate`, die das gewählte Format (`DD.MM.YYYY`, `YYYY-MM-DD` oder `MM/DD/YYYY`) lädt und auf den Erinnerungstext auf der Startseite anwendet. Beim Zurückkehren aus den Einstellungen wird dieses Format automatisch aktualisiert.

### 5. Erster Wochentag im Kalender
* **Datei:** [lib/features/calender/screens/calendar_screen.dart](file:///c:/Users/rober/Flutter-Project/Work/easy_quill/lib/features/calender/screens/calendar_screen.dart)
* **Änderung:** Laden der `startOfWeek`-Einstellung und Übergabe des entsprechenden Werts (`StartingDayOfWeek.sunday` oder `StartingDayOfWeek.monday`) an das `TableCalendar`-Widget.

---

## Verifizierung
* `flutter analyze` wurde ausgeführt. Der Code baut fehlerfrei. Es wurden nur bereits vorhandene Deprecations und Lints in anderen Teilen der App gemeldet (keine Fehler durch unsere neuen Implementierungen).
