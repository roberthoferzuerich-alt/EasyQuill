# EasyQuill 🪶

Ein moderner, leistungsstarker und datenschutzfreundlicher Notizen-Editor für Cross-Platform Mobile- & Desktop-Anwendungen, entwickelt mit **Flutter** und **Isar Database**.

---

## 📌 Über das Projekt

**EasyQuill** vereint das Beste aus zwei Welten: Einen intuitiven **Rich-Text-Editor (Flutter Quill)** für visuell gestaltete Notizen und einen dedizierten **Markdown-Editor** für strukturierte Text-Dokumente. Sämtliche Daten werden zu 100% lokal auf Ihrem Gerät gespeichert, schnell verarbeitet und können flexibel exportiert, gesichert oder über Kategorien und Tags organisiert werden.

---

## ✨ Hauptfunktionen

### 📝 Editor & Gestaltung
- **Rich-Text-Editor (Flutter Quill):** Formatierungen wie Fett, Kursiv, Unterstrichen, Aufzählungen, Nummerierungen, Überschriften, Textfarben und mehr.
- **Markdown-Unterstützung & Fehlerengine:** Nahtloser Notizmodus mit Syntax-Highlighting, GitHub-Style-Vorschau (Code-Blöcke, Tabellen, Zitate), Tabellen-Editor, Vorlagen, 1-Klick-Import aus der Zwischenablage sowie eingebauter **Live-Fehlerengine** (farbige Markierung, 1-Klick-Korrektur mit Rückgängig und ausführliche Erklärungen mit Vorher/Nachher-Beispielen).
- **Auto-Save & Wortzähler:** Automatisches Zwischenspeichern nach 2 Sekunden sowie Live-Anzeige von Wörtern und Zeichen in beiden Editoren.
- **Bilder & Fliegender Bildrahmen (Textumfluss):** Bilder direkt einfügen & zuschneiden (kurze `eqimg://`-Verweise ohne Base64-Textwand) sowie **frei beweglicher, skalierbarer Bildrahmen**, um den der Text nach dem Fixieren in Vorschau und HTML-Export herumfließt.
- **Individuelle Notiz-Gestaltung:** Einstellbare Hintergrundfarben, benutzerdefinierte Hintergründe & Muster, Transparenzen, Schriftarten und Schriftgrößen pro Notiz.

### 🗂️ Organisation & Produktivität
- **Anheften, PIN-Sperre & Mehrfachauswahl:** Wichtige Notizen anpinnen, private Notizen per PIN sperren (Vorschau ausgeblendet) und per Mehrfachauswahl mehrere Kacheln gleichzeitig archivieren, kategorisieren, anpinnen oder löschen.
- **Kalenderansicht & Erinnerungen:** Setzen und Entfernen von Erinnerungsdaten mit Kalenderübersicht, **lokalen Push-Benachrichtigungen** und **Deep-Link** direkt in die jeweilige Notiz.
- **Archiv & Papierkorb:** Ordnung halten mit Notiz-Archivierung und sicherem Papierkorb — direkt erreichbar über das **Papierkorb-Symbol auf jeder Notiz-Kachel** (inkl. *Rückgängig*-SnackBar) sowie direkt in der **AppBar des Rich-Text- und Markdown-Editors**.
- **Raster- & Listenansicht:** Dynamisches Staggered-Grid- oder klassisches Listen-Layout.

### 📄 Export, Drucken & Sharing
- **Nativer PDF-Export:** Konvertierung von Rich-Text- und Markdown-Notizen in sauber formatierte PDF-Dokumente.
- **Druckfunktion:** Direktes Drucken aus der App über das Betriebssystem.
- **Teilen:** Weitergabe von Notiz-Inhalten an andere Apps.

### 💾 Backup & Datenkontrolle
- **100% Lokal & Datenschutz:** Kein Zwang zu Online-Accounts oder Cloud-Servern.
- **Isar Community NoSQL Datenbank:** Extrem schnelle, reaktive Datenhaltung mit Live-Streams auf Android/iOS/Desktop sowie sauber getrenntem Web-Speicher (Conditional Imports).
- **Lokale Backups:** Erstellung zeitgestempelter Datenbank-Backups (`.isar`), sichere Wiederherstellung mit Rollback-Schutz und Export.
- **Automatische Backups:** Periodische, automatische Sicherungen mit einstellbarem Intervall (Täglich / 3 Tage / Wöchentlich / 14 Tage) und automatischer Rotation (behält die letzten 5 automatischen Backups).
- **JSON-Export & -Import / Android ↔ WebApp Übertragung:** Plattform- und datenbankunabhängiges JSON-Format sowie dedizierter Menüpunkt **„Android ↔ WebApp kopieren“** zum verlustfreien Übertragen einzelner oder aller Beiträge in beide Richtungen (inkl. Vorschau, Einzelauswahl und Duplikat-Schutz).
- **Benutzerhandbuch & Releases:** Integriertes durchsuchbares Benutzerhandbuch (`#/manual`) sowie Release-Historie (`#/releases`) mit automatischer Release-Prüfung (`tool/check_release.dart`).

### 🎨 Theme & Personalisierung
- **Dark Mode & Light Mode:** Nahtloser Wechsel zwischen hellem und dunklem Design.
- **Farbthemen:** Wählbare Akzentfarben (Amber, Blau, Grün, Lila, Rot, Orange).

---

## 🛠️ Technologie-Stack

| Komponente | Technologie / Package |
| :--- | :--- |
| **Framework** | [Flutter](https://flutter.dev/) (Dart SDK ^3.11.5) |
| **Datenbank** | [Isar Community](https://pub.dev/packages/isar_community) (`isar_community`, `isar_community_flutter_libs`) |
| **Rich Text Editor** | [Flutter Quill](https://pub.dev/packages/flutter_quill) |
| **Markdown** | `flutter_markdown_plus`, `markdown`, `vsc_quill_delta_to_html` |
| **Benachrichtigungen** | `flutter_local_notifications`, `timezone`, `flutter_timezone` |
| **PDF & Drucken** | `pdf`, `printing` |
| **Kalender** | `table_calendar` |
| **Grid-Layout** | `flutter_staggered_grid_view` |
| **Lokale Speicherung** | `path_provider`, `shared_preferences` |

---

## 📁 Projektstruktur

```
easy_quill/
├── assets/                  # App-Icons, Bilder und Assets
├── lib/
│   ├── main.dart            # Haupteinstiegspunkt der Anwendung & Theme-Management
│   ├── data/
│   │   ├── models/          # NoteModel (Conditional Exports für Native/Isar & Web) & Mappings
│   │   └── services/        # DatabaseService, IO/Web-Backends (CRUD, Auto-Backup, JSON) & NotificationService
│   ├── features/
│   │   ├── about/           # Über EasyQuill / App-Info Screen
│   │   ├── archive/         # Archivierte Notizen
│   │   ├── calender/        # Kalender & Erinnerungsübersicht
│   │   ├── editor/          # Rich-Text & Markdown Editoren & PDF-Macher
│   │   ├── help/            # Hilfe- & Anleitungsscreens
│   │   ├── home/            # Hauptansicht (Grid/Liste, Suche, Filter)
│   │   ├── settings/        # Einstellungen, Theme-Wahl & Backup-Verwaltung
│   │   ├── tags/            # Tag-Verwaltung & Filterung
│   │   └── trash/           # Papierkorb & Papierkorb-Verwaltung
│   └── theme/               # Theme-Definitionen & Stile
├── test/                    # Unit-Tests (NoteModel, DatabaseService, Auto-Backup, JSON)
├── pubspec.yaml             # Projekt-Konfiguration & Abhängigkeiten
└── task.md                  # Entwicklungs-Aufgaben & Refactoring-Status
```

---

## 🚀 Installation & Start

### Voraussetzungen
- [Flutter SDK](https://docs.flutter.dev/get-started/install) (Version 3.11+ empfohlen)
- Dart SDK
- Android Studio / VS Code mit Flutter-Extension

### Schritt-für-Schritt Anleitung

1. **Repository klonen:**
   ```bash
   git clone https://github.com/roberthoferzuerich-alt/EasyQuill.git
   cd EasyQuill
   ```

2. **Abhängigkeiten installieren:**
   ```bash
   flutter pub get
   ```

3. **Isar Code-Generator ausführen (falls notwendig):**
   ```bash
   dart run build_runner build
   ```

4. **App starten:**
   ```bash
   flutter run
   ```

5. **Tests & Builds ausführen:**
   ```bash
   flutter test
   flutter build apk --debug
   flutter build web
   ```

### Android Release-Signierung (optional)
Für produktive Release-Builds kann eine Datei `android/key.properties` (wird über `.gitignore` nicht eingecheckt) mit `storeFile`, `storePassword`, `keyAlias` und `keyPassword` angelegt werden. Solange diese Datei nicht existiert, fällt der Release-Build automatisch auf die Debug-Signierung zurück.

---

## 📱 Screenshots & Demo

*(Platzhalter für Anwendungs-Screenshots)*

---

## 📜 Lizenz & Entwickler

Entwickelt für effizientes, lokales Notiz-Management. 
Repository: [EasyQuill auf GitHub](https://github.com/roberthoferzuerich-alt/EasyQuill.git)
