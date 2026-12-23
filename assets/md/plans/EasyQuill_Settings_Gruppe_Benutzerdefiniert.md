# Plan: Neue Settings-Gruppe "Benutzerdefiniert" und Integration

Dieser Plan beschreibt die Erweiterung der Einstellungen in `easy_quill` um eine neue Gruppe **Benutzerdefiniert** (Custom) mit funktionalen Einträgen, die sich auf das Verhalten der App auswirken.

## Zu implementierende Einstellungen in "Benutzerdefiniert"

1. **Bearbeitungseinstellungen** (Standard-Schriftart für neue Notizen)
   * Ermöglicht die Wahl der Standardschriftart für neu erstellte Notizen im Editor.
   * Speicher-Schlüssel: `defaultFontFamily` (Standard: `'Standard'`)
2. **Erscheinungsbild** (Accent-Farbe / Design-Farbe der App)
   * Ermöglicht das Ändern der globalen Theme-Farbe der App.
   * Speicher-Schlüssel: `themeColor` (Standard: `'Amber'`)
3. **Datumsformat** (Format für Erinnerungen)
   * Ändert die Anzeige des Datums bei Erinnerungen auf der Startseite.
   * Speicher-Schlüssel: `dateFormat` (Standard: `'DD.MM.YYYY'`)
4. **Start der Woche** (Erster Wochentag im Kalender)
   * Legt fest, ob die Woche im Kalender mit Montag oder Sonntag beginnt.
   * Speicher-Schlüssel: `startOfWeek` (Standard: `'monday'`)

---

## Proposed Changes

### 1. App Theme & Design-Farbe

#### [MODIFY] [main.dart](file:///c:/Users/rober/Flutter-Project/Work/easy_quill/lib/main.dart)
* Hinzufügen eines globalen `ValueNotifier<Color>` für die dynamische Accent-Farbe.
* Auslesen der gespeicherten Theme-Farbe beim App-Start in `main()`.
* Einbinden des Notifiers im `MaterialApp`-Builder für ein dynamisches Theme.

### 2. Einstellungen-UI

#### [MODIFY] [settings_screen.dart](file:///c:/Users/rober/Flutter-Project/Work/easy_quill/lib/features/settings/screens/settings_screen.dart)
* Laden und Speichern der neuen Einstellungen in SharedPreferences:
  * `_defaultFontFamily`
  * `_themeColor`
  * `_dateFormat`
  * `_startOfWeek`
* Hinzufügen der neuen Gruppe `Benutzerdefiniert` am Ende des `ListView` mit folgenden UI-Elementen:
  * **Bearbeitungseinstellungen**: Dropdown zur Auswahl der Standard-Schriftart (`Standard`, `Schreibmaschine`, `Handschrift`, `Serif`).
  * **Erscheinungsbild**: Dropdown zur Auswahl der Theme-Farbe (`Amber`, `Blau`, `Grün`, `Lila`, `Rot`, `Orange`). Bei Änderung wird `themeColorNotifier` aktualisiert.
  * **Datumsformat**: Dropdown zur Auswahl des Datumsformats (`DD.MM.YYYY`, `YYYY-MM-DD`, `MM/DD/YYYY`).
  * **Start der Woche**: Dropdown zur Auswahl des ersten Wochentags (`Montag`, `Sonntag`).

### 3. Editor-Schriftart bei neuen Notizen

#### [MODIFY] [editor_screen.dart](file:///c:/Users/rober/Flutter-Project/Work/easy_quill/lib/features/editor/screens/editor_screen.dart)
* Laden der gespeicherten `defaultFontFamily` aus `SharedPreferences` bei der Initialisierung einer neuen Notiz.

### 4. Datumsformat in Erinnerungen

#### [MODIFY] [home_screen.dart](file:///c:/Users/rober/Flutter-Project/Work/easy_quill/lib/features/home/screens/home_screen.dart)
* Laden des gewählten `dateFormat` beim Start.
* Hinzufügen einer Formatierungsmethode, die das gewählte Format auf den Reminder-Text anwendet.

### 5. Erster Wochentag im Kalender

#### [MODIFY] [calendar_screen.dart](file:///c:/Users/rober/Flutter-Project/Work/easy_quill/lib/features/calender/screens/calendar_screen.dart)
* Laden des Werts `startOfWeek` beim Start.
* Zuweisen von `StartingDayOfWeek.monday` oder `StartingDayOfWeek.sunday` an das `TableCalendar`-Widget.

---

## Verification Plan

### Manual Verification
1. Öffne die Einstellungen und wähle unter **Benutzerdefiniert** -> **Erscheinungsbild** eine andere Farbe aus (z. B. Blau). Die gesamte App (AppBar, Buttons, ChoiceChips) sollte sich sofort blau färben.
2. Erstelle eine neue Notiz. Die Schriftart im Editor sollte mit der unter **Bearbeitungseinstellungen** konfigurierten Standardschriftart übereinstimmen.
3. Ändere das **Datumsformat** (z. B. auf `YYYY-MM-DD`). Setze eine Erinnerung für eine Notiz. Das Datum der Erinnerung auf dem HomeScreen sollte im Format `2026-06-19 11:54` angezeigt werden.
4. Ändere den **Start der Woche** (z. B. auf `Sonntag`). Öffne den Kalender und vergewissere dich, dass die Woche mit Sonntag statt Montag beginnt.
