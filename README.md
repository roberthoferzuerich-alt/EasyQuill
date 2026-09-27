# EasyQuill 🪶

Ein moderner, leistungsstarker und datenschutzfreundlicher Notizen-Editor für Cross-Platform Mobile- & Desktop-Anwendungen, entwickelt mit **Flutter** und **Isar Database**.

---

## 📌 Über das Projekt

**EasyQuill** vereint das Beste aus zwei Welten: Einen intuitiven **Rich-Text-Editor (Flutter Quill)** für visuell gestaltete Notizen und einen dedizierten **Markdown-Editor** für strukturierte Text-Dokumente. Sämtliche Daten werden zu 100% lokal auf Ihrem Gerät gespeichert, schnell verarbeitet und können flexibel exportiert, gesichert oder über Kategorien und Tags organisiert werden.

---

## ✨ Hauptfunktionen

### 📝 Editor & Gestaltung
- **Rich-Text-Editor (Flutter Quill):** Formatierungen wie Fett, Kursiv, Unterstrichen, Aufzählungen, Nummerierungen, Überschriften, Textfarben und mehr.
- **Markdown-Unterstützung:** Nahtloser Notizmodus für Syntax-Highlighter, Vorschau und native Markdown-Dateien.
- **Bilder-Integration:** Bilder direkt in Notizen einfügen mit automatischer lokaler Bild-Speicherung.
- **Individuelle Notiz-Gestaltung:** Einstellbare Hintergrundfarben, benutzerdefinierte Hintergründe & Muster, Transparenzen, Schriftarten und Schriftgrößen pro Notiz.

### 🗂️ Organisation & Produktivität
- **Anheften (Pinning):** Wichtige Notizen direkt ganz oben im Feed fixieren.
- **Tags & Kategorien:** Flexible Verschlagwortung zur schnellen Filterung.
- **Volltextsuche:** Schnelle Echtzeit-Suche über alle Titel, Inhalten und Tags.
- **Kalenderansicht & Erinnerungen:** Setzen von Erinnerungsdaten mit integrierter Kalenderübersicht.
- **Archiv & Papierkorb:** Ordnung halten mit Notiz-Archivierung und sicherem Papierkorb (Wiederherstellen oder endgültiges Löschen).
- **Raster- & Listenansicht:** Dynamisches Staggered-Grid- oder klassisches Listen-Layout.

### 📄 Export, Drucken & Sharing
- **Nativer PDF-Export:** Konvertierung von Rich-Text- und Markdown-Notizen in sauber formatierte PDF-Dokumente.
- **Druckfunktion:** Direktes Drucken aus der App über das Betriebssystem.
- **Teilen:** Weitergabe von Notiz-Inhalten an andere Apps.

### 💾 Backup & Datenkontrolle
- **100% Lokal & Datenschutz:** Kein Zwang zu Online-Accounts oder Cloud-Servern.
- **Isar NoSQL Datenbank:** Extrem schnelle, reaktive Datenhaltung mit Live-Streams für sofortige UI-Updates.
- **Lokale Backups:** Erstellung zeitgestempelter Datenbank-Backups (`.isar`), Wiederherstellung und Export.

### 🎨 Theme & Personalisierung
- **Dark Mode & Light Mode:** Nahtloser Wechsel zwischen hellem und dunklem Design.
- **Farbthemen:** Wählbare Akzentfarben (Amber, Blau, Grün, Lila, Rot, Orange).

---

## 🛠️ Technologie-Stack

| Komponente | Technologie / Package |
| :--- | :--- |
| **Framework** | [Flutter](https://flutter.dev/) (Dart SDK ^3.11.5) |
| **Datenbank** | [Isar Database](https://isar.dev/) (`isar`, `isar_flutter_libs`) |
| **Rich Text Editor** | [Flutter Quill](https://pub.dev/packages/flutter_quill) |
| **Markdown** | `flutter_markdown`, `markdown`, `vsc_quill_delta_to_html` |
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
│   │   ├── models/          # Isar-Notizmodelle (NoteModel) & Mappings
│   │   └── services/        # DatabaseService (CRUD, Backup, Restore)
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
   dart run build_runner build --delete-conflicting-outputs
   ```

4. **App starten:**
   ```bash
   flutter run
   ```

---

## 📱 Screenshots & Demo

*(Platzhalter für Anwendungs-Screenshots)*

---

## 📜 Lizenz & Entwickler

Entwickelt für effizientes, lokales Notiz-Management. 
Repository: [EasyQuill auf GitHub](https://github.com/roberthoferzuerich-alt/EasyQuill.git)
