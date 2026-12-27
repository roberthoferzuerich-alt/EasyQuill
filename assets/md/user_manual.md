# EasyQuill Benutzerhandbuch 🪶

Willkommen im offiziellen Benutzerhandbuch von **EasyQuill** – deinem schnellen, 100 % lokalen Rich-Text- und Markdown-Notizen-Editor für Android, Desktop und Web.

---

## 1. Erste Schritte & Benutzeroberfläche

Nach dem Start öffnet sich die **Startseite** mit allen aktiven Notizen.

* **Menü öffnen (Drawer):** Tippe oben links auf das **☰ Menü-Symbol** (oder wische vom linken Bildschirmrand nach rechts), um auf Kalender, Tags, Archiv, Papierkorb, Hilfe-Center, Benutzerhandbuch, Releases, Einstellungen und Über mich zuzugreifen.
* **Kategorien-Leiste:** Direkt unter der AppBar kannst du durch deine Kategorien scrollen und die Notizen mit einem Tipp filtern.
* **Ansicht & Sortierung:** Über das **⋮ Drei-Punkte-Menü** oben rechts wechselst du zwischen **Rasteransicht** (Kacheln) und **Listenansicht** und legst die Sortierung fest (Bearbeitungszeit, Erstellungszeit oder A–Z / Z–A).
* **Neue Notiz erstellen:** Tippe unten rechts auf den **+ Button**. Je nach Einstellung kannst du zwischen *Standard-Notiz (Rich-Text)*, *Markdown-Notiz*, *Vorlagen* oder *Markdown aus Zwischenablage* wählen.

> **Tipp:** In den **Einstellungen** kannst du festlegen, ob der **+ Button** immer nachfragt oder direkt deinen bevorzugten Editor öffnet.

---

## 2. Standard-Notiz (Rich-Text-Editor)

Der Rich-Text-Editor eignet sich ideal für visuell gestaltete Notizen, Checklisten und Lernzettel.

### Formatierung & Textgröße
* Nutze die **Formatierungsleiste** am unteren Rand für **Fett**, *Kursiv*, Unterstrichen, Durchgestrichen, Überschriften (H1–H3), Aufzählungen, nummerierte Listen, Checklisten, Zitate und Links.
* Mit dem **Schriftgrößen-Schieberegler** über der Toolbar passt du die Textgröße jeder Notiz stufenlos an (80 % – 160 %).

### Farben, Schriftarten & Schul-Motive
* Tippe in der AppBar auf das **🎨 Farbpaletten-Symbol**, um:
  1. **Farben:** Helle Pastelltöne oder dunkle Hintergründe zu wählen (Text- und Icon-Farben passen sich automatisch an).
  2. **Motive:** *Linien (Schule)*, *Karos (Mathe)*, *Punkte*, *Notenlinien*, *Cornell-Methode* oder eigene **Hintergrund-Widgets** über die Seite zu legen.
  3. **Schriftarten:** Zwischen *Standard*, *Handschrift*, *Schreibmaschine* und *Serif* zu wechseln.

### Bilder einfügen & bearbeiten
* Tippe auf das **🖼️ Bild-Symbol**, um ein Foto aus der Galerie einzufügen.
* Im **Bild-Zuschnitt-Dialog** kannst du das Bild drehen, auf exakte Seitenverhältnisse (`Frei`, `1:1`, `4:3`, `16:9`) zuschneiden und für optimale Performance skalieren.
* Ein Tipp auf ein eingefügtes Bild im Text öffnet die **Bild-Optionen** (Breite, Ausrichtung, Zoom, Zuschneiden, Kopieren, Teilen, Löschen).

### Auto-Save & Statuszeile
* Deine Änderungen werden **automatisch nach 2 Sekunden** zwischengespeichert sowie beim Verlassen des Editors gesichert.
* Die untere Statuszeile zeigt live die Anzahl der Wörter, Zeichen und den Speicherstatus an.

---

## 3. Markdown-Editor

Der Markdown-Editor richtet sich an alle, die strukturiert, ablenkungsfrei und portabel schreiben möchten.

### Ansichtsmodi
* Über das **Ansichts-Symbol** oben rechts wechselst du per Tipp zwischen:
  1. **Split-View:** Quelltext links, GitHub-Style-Vorschau rechts nebeneinander.
  2. **Nur Editor:** Volle Breite für den Quelltext mit Live-Syntax-Highlighting.
  3. **Nur Vorschau:** Saubere Leseansicht mit auswählbarem Text.

### Markdown-Toolbar & Tabellen-Editor
* Die horizontale Toolbar bietet Schnell-Buttons für Fett (`**`), Kursiv (`*`), Durchgestrichen (`~~`), H1–H3, Listen, Zitate, Inline-Code, Code-Blöcke, Links, Trennlinien, Bilder und den **Fliegenden Bildrahmen**.
* Über das **Tabellen-Symbol** öffnest du einen interaktiven **Tabellen-Editor**, in dem du Spalten- und Zeilenzahl sowie Zellinhalte bequem einträgst – EasyQuill erzeugt automatisch sauberes Markdown.
* Über das **🎨 Farbpaletten-Symbol** in der AppBar kannst du auch Markdown-Notizen eigene Hintergrundfarben und Muster geben.

### Bilder & Fliegender Bildrahmen (Textumfluss)
* **Saubere Bild-Verweise (`eqimg://...`):** Eingefügte Bilder (auch in der WebApp) werden automatisch platzsparend gespeichert und im Markdown-Quelltext als kurzer, übersichtlicher Verweis `![Bild](eqimg://bild_...)` statt als langer Base64-Textblock angezeigt.
* **Fliegender Bildrahmen:** Tippe in der AppBar oder Toolbar auf das **🖼️ Rahmen-Symbol („Fliegender Bildrahmen“)**:
  1. Wähle ein Bild aus (und schneide es bei Bedarf zu) – es erscheint als **frei beweglicher Rahmen** über deinem Dokument.
  2. **Positionieren & Skalieren:** Ziehe den Rahmen an die gewünschte Stelle im Text (EasyQuill erkennt automatisch *Links*, *Zentriert* oder *Rechts* – alternativ oben per Chip wählbar) und ändere die Größe über den **Eck-Griff** unten rechts.
  3. **Fixieren (`✓ Fixieren`):** Verankert das Bild am gewählten Absatz (`![Bild|float=left,width=200](eqimg://...)`). In der **Vorschau** und beim **HTML-Export** fließt der Text anschließend sauber seitlich neben und in voller Breite unterhalb des Bildrahmens herum!

### Seitenumbrüche mit Seitennummer, Inhaltsverzeichnis & Suchen/Ersetzen
* **Seitenumbruch (`<!-- pagebreak -->`):** Über das **Seitenumbruch-Symbol** in der Toolbar fügst du einen expliziten Seitenumbruch ein. In der Vorschau erscheint eine saubere Trennlinie inkl. **Seitennummer-Plakette** (z. B. `Seitenumbruch` + **`Seite 2 / 3`**). Beim PDF- und HTML-Druck beginnt danach automatisch eine neue A4-Seite.
* **Kapitel-Inhaltsverzeichnis:** Tippe in der AppBar (oder im `⋮`-Menü) auf das **Inhaltsverzeichnis-Symbol**, um alle `#`-, `##`- und `###`-Überschriften mit Zeilennummer zu sehen und mit einem Klick zum gewünschten Kapitel zu springen.
* **Vorlese- & Buchmodus (Vollbild):** Tippe auf das **📖 Buch-Symbol** (oder `⋮ → Vorlese- & Buchmodus`), um die Geschichte im ruhigen Vollbild-Modus zu lesen – mit **Sepia-, Nachtlicht- und Hell-Design**, Schriftgrößen-Regler, seitenweisem Blättern entlang der Seitenumbrüche und **1-Klick-Vorlesen (TTS)**.
* **Suchen & Ersetzen:** Über das **🔍 Lupen-Symbol** durchsuchst du das aktuelle Dokument live; über `⋮ → Suchen & Ersetzen` öffnest du den Suchen-&-Ersetzen-Dialog inkl. **Rückgängig / Wiederholen**.

### Vorlagen & Zwischenablage-Import
* Beim Erstellen einer neuen Notiz kannst du fertige **Vorlagen** (*Checkliste*, *Meeting*, *Tagebuch*, *Projekt-Notiz*) nutzen.
* Mit **Markdown aus Zwischenablage** übernimmst du kopierte Texte (z. B. Chat-Verläufe oder Dokumentation) mit einem Tipp direkt als formatierte Markdown-Notiz.

---

## 4. Markdown-Fehlerengine (Live-Prüfung)

EasyQuill enthält eine eingebaute **Markdown-Fehlerengine**, die deinen Quelltext während des Tippens auf Syntaxfehler prüft.

### Farbliche Hervorhebung im Text
Erkannte Stellen werden direkt im Markdown-Editor farblich markiert (Wellenlinie + leichte Hintergrund-Tönung):
* **Rot (Fehler):** Syntax, die von Markdown-Parsern nicht richtig gerendert wird (z. B. `#Titel` ohne Leerzeichen, `[Link] (url)` mit Leerzeichen, vertauschte Klammern `(Text)[url]`, nicht geschlossener Code-Block ` ``` `, fehlende Tabellen-Trennzeile `| --- |`, mehr als 6 `#`).
* **Orange (Warnung):** Unvollständige Formatierungen wie offene `**`, `` ` `` oder `~~`, fehlendes Leerzeichen nach `-` oder `>`, ungleiche Spaltenanzahl in Tabellen oder leere Link-URLs.
* **Blau (Hinweis):** Stil- und Strukturhinweise wie übersprungene Überschriften-Ebenen (`H1 → H3`), fehlende Leerzeile vor Überschriften oder mehrere Leerzeilen hintereinander.

### Fehler-View & 1-Klick-Korrektur
1. Tippe ganz links in der Markdown-Toolbar auf den farbigen **Status-Button** (`OK` in Grün oder die Anzahl der Meldungen in Rot/Orange/Blau) – alternativ über `⋮ → Markdown prüfen`.
2. Tippe auf eine Meldung in der Liste, um den Cursor direkt an die markierte Stelle im Editor zu setzen.
3. Tippe auf **Korrigieren**, um den Vorschlag zu übernehmen – oder auf **Alle korrigieren**, um alle automatisch behebbaren Stellen auf einmal zu reparieren.
4. Über **Rückgängig** in der Meldung unten kannst du jede Korrektur sofort wieder rückgängig machen.
5. Tippe auf **Erklärung**, um eine ausführliche Begründung sowie ein konkretes **Vorher / Nachher**-Beispiel aufzuklappen.

> **Hinweis:** Code innerhalb von Code-Blöcken (` ``` ... ``` `) wird automatisch von der Prüfung ausgenommen.

---

## 5. Organisation, Schutz & Erinnerungen

### Tags & Kategorien
* Weise jeder Notiz im Editor über das **🏷️ Etikett-Symbol** eine oder mehrere Kategorien zu.
* Im Hauptmenü unter **Tags** kannst du Kategorien erstellen, umbenennen (wird automatisch in allen Notizen angepasst) oder löschen.

### Anpinnen, PIN-Sperre & Mehrfachauswahl
* **Anpinnen:** Angepinnte Notizen bleiben immer ganz oben auf der Startseite.
* **PIN-Sperre:** Schütze sensible Notizen über das Kontextmenü (*lange gedrückt halten → Sperre hinzufügen*) per PIN. Gesperrte Notizen zeigen auf der Kachel keinen Inhalt an.
* **Mehrfachauswahl:** Über das Auswahl-Symbol in der Startseiten-AppBar wählst du mehrere Notizen gleichzeitig aus, um sie gesammelt anzupinnen, zu kategorisieren, zu archivieren oder in den Papierkorb zu verschieben.

### Kalender & Erinnerungen
* Tippe im Editor auf das **⏰ Wecker-Symbol**, um ein Erinnerungsdatum mit Uhrzeit zu setzen (oder bestehende Erinnerungen zu ändern/entfernen).
* Auf Android/iOS plant EasyQuill eine **lokale Push-Benachrichtigung** – ein Tipp darauf öffnet direkt die zugehörige Notiz.
* Im **Kalender** (Menü oder AppBar-Icon) siehst du alle Notizen nach Tagen gruppiert.

### Archiv & Papierkorb
* **Archivieren:** Blendet Notizen auf der Startseite aus, ohne sie zu löschen.
* **Papierkorb:** Gelöschte Notizen (über den Papierkorb-Button auf der Kachel, in der Editor-AppBar oder im Kontextmenü) landen zuerst sicher im Papierkorb. Dort kannst du sie jederzeit wiederherstellen oder endgültig löschen.

---

## 6. Import, Export & Drucken

* **Dateien importieren:** Über `⋮ → Dateien importieren` auf der Startseite importierst du `.txt`- und `.md`-Dateien direkt als neue Notizen.
* **PDF-Export mit Buch-Fußzeile:** Erzeugt sauber formatierte PDF-Dokumente mit Unicode-Schriftarten (inkl. Umlauten, Gedankenstrichen, Pfeilen, Tabellen, Code-Blöcken und eingebetteten Bildern) sowie einer dezenten **Buch-Fußzeile** mit Titel, Ersteller und **`Seite X / Y`** auf jeder Seite.
* **HTML-Export:** Exportiert Rich-Text- und Markdown-Notizen als eigenständige, formatierte `.html`-Datei zum Teilen oder Öffnen im Browser.
* **Drucken (Markdown):** Druckt wahlweise die formatierte Vorschau oder den reinen Markdown-Quellcode direkt über den System-Druckdialog.

---

## 7. Backup, Übertragung (Android ↔ WebApp) & Datensicherheit

EasyQuill speichert alle Daten **zu 100 % lokal** – ohne Cloud-Zwang und ohne Benutzerkonto.

### Beiträge zwischen Android & WebApp kopieren
Über den Menüpunkt **☰ → Android ↔ WebApp kopieren** überträgst du einzelne oder alle Beiträge verlustfrei in **beide Richtungen**:
* **Einzelner Beitrag:** Halte eine Notiz-Kachel lange gedrückt → **„Für Android/WebApp kopieren“** (kopiert den Beitrag inkl. Formatierung, Markdown, Bildern, Farben & Tags in die Zwischenablage).
* **Alle Beiträge:** Im Screen *Android ↔ WebApp kopieren* über **„Alle als JSON speichern/teilen“** oder **„In Zwischenablage kopieren“**.
* **Übernehmen mit Vorschau & Duplikat-Schutz:** Auf dem Zielgerät die `.json`-Datei laden oder den Text einfügen (`Strg+V` / *Aus Zwischenablage einfügen*), gewünschte Beiträge per Checkbox auswählen (bereits vorhandene Einträge werden automatisch erkannt) und auf **„Übernehmen“** tippen.

### 1-Klick Heimnetz-Sync (Raspberry Pi `/tmp`)
Wenn du EasyQuill parallel auf PC (WebApp) und Android-Tablet nutzt, kannst du alle Beiträge im eigenen WLAN über einen kleinen lokalen Sync-Server auf deinem Raspberry Pi (`server/easyquill_pi_sync.py`) austauschen:
* **Einrichten:** Einmalig unter **☰ → Android ↔ WebApp kopieren** die Raspberry-Pi-URL (z. B. `http://192.168.1.119:8765`) und optional deine PIN/Token speichern.
* **1-Klick-Sync auf der Startseite:** Danach reicht oben in der Startleisten-AppBar ein Klick auf das **☁️ Cloud-Sync-Icon** – dort siehst du den letzten Sync-Zeitpunkt und kannst sofort **An Pi senden** oder **Vom Pi laden**.

### Backups unter Einstellungen → Backup & Wiederherstellung

| Methode | Format | Ideal für |
| :--- | :--- | :--- |
| **Lokales Backup** | `.isar` | Schnelle Vollsicherung direkt in der App (inkl. Rollback-Schutz beim Wiederherstellen) |
| **Automatisches Backup** | `.isar` | Regelmäßige Sicherung (Täglich / 3 Tage / Wöchentlich / 14 Tage), behält automatisch die letzten 5 Stände |
| **JSON-Export / -Import** | `.json` | Plattform- & geräteübergreifende Sicherung (Android ↔ Web ↔ Desktop), wahlweise *Hinzufügen* oder *Ersetzen* |

---

## 8. Personalisierung & Releases

* **Light & Dark Mode:** In den **Einstellungen** schaltest du jederzeit live zwischen hellem und dunklem Design um.
* **Akzentfarbe:** Wähle aus *Amber*, *Blau*, *Grün*, *Lila*, *Rot* und *Orange*.
* **Hintergrund-Widgets:** Erstelle unter **Einstellungen → Hintergrund-Widgets** eigene Vorlagen mit Wunschfarbe, Muster und einstellbarer Deckkraft – diese stehen danach direkt im Editor zur Verfügung.
* **Releases & Neuerungen:** Im Hauptmenü unter **Releases & Neuerungen** findest du jederzeit die vollständige Versionshistorie mit allen neuen Funktionen und Verbesserungen.

---

## 9. Geschichten (Zoe & Jil), KI-Geschichten-Import & Sammelband

Der Reiter **📖 Geschichten** bündelt alle Gute-Nacht-Geschichten und bietet direkte Unter-Filter für **Alle Geschichten**, **Zoe** und **Jil**.

### Zuweisung, Ersteller & Datum
* **Direkt im Editor zuweisen:** Unterhalb des Titels kannst du jede Geschichte jederzeit per Chip als **Geschichte**, **Zoe** und/oder **Jil** markieren oder umhängen.
* **Ersteller & Datum:** Rechts neben dem Titel stehen der **Ersteller** (z. B. `Robert`) und das **Datum** (antippbar zum Ändern) – beide erscheinen auch auf den Kacheln der Startseite sowie in der PDF-Fußzeile.

---

### Beispiel: KI-Geschichten-Import (Schritt für Schritt)

Mit dem Button **✨ KI-Prompt & Import** in der Unterleiste von **Geschichten** kannst du Geschichten aus Gemini, ChatGPT oder Antigravity mit wenigen Klicks sauber formatiert in EasyQuill übernehmen.

#### Schritt 1: Prompt-Art wählen & kopieren
1. Wechsle auf der Startseite in den Reiter **📖 Geschichten** und klicke auf **✨ KI-Prompt & Import**.
2. Wähle oben die gewünschte **Prompt-Art**:
   * **Neue Geschichte:** Erstellt einen fertigen Prompt, damit die KI eine neue 3-Kapitel-Geschichte inkl. Seitenumbrüchen schreibt.
   * **Fertige umwandeln:** Erstellt einen Abschluss-Prompt, den du unter eine *bereits ausgearbeitete Geschichte* im Chat einfügst, um sie unverändert in das EasyQuill-JSON-Format umzuwandeln.
3. Wähle **Zoe**, **Jil** oder beide aus und klicke auf **Import-Prompt kopieren** (bzw. **Umwandlungs-Prompt kopieren**).
4. Füge den kopierten Prompt in deinen KI-Chat ein und sende ihn ab.

#### Schritt 2: Beispiel einer fertigen KI-JSON-Antwort
Die KI antwortet mit einem gültigen EasyQuill-JSON-Block wie in diesem Beispiel:

```json
{
  "title": "Der kleine Wolken-Wal und das Mondlied",
  "isMarkdown": true,
  "tags": ["Geschichten", "Zoe", "author:Robert"],
  "createdAt": "2026-12-27T20:00:00.000",
  "markdownText": "# Der kleine Wolken-Wal und das Mondlied\n*Eine Gute-Nacht-Geschichte für Zoe*\n\n## Kapitel 1: Die schwimmende Insel am Nachthimmel\n\nHoch über den verschneiten Dächern lebte ein winziger Wolken-Wal namens **Balo**. Jeden Abend schwamm er von einer Sternengruppe zur nächsten und zählte, ob alle Lichter funkelten.\n\n<!-- pagebreak -->\n\n## Kapitel 2: Ein Konzert aus Sternenklang\n\nBalo blies eine schillernde Fontäne aus klingenden Seifenblasen in den Nachthimmel. Der Mond lächelte erleichtert und summte wieder sein sanftes Schlaflied.\n\n*Gute Nacht, Zoe!*"
}
```

> **Tipp:** Du musst das JSON nicht mühsam bereinigen – selbst wenn die KI noch Text davor/danach oder ` ```json ... ``` `-Markierungen ausgibt, erkennt und extrahiert EasyQuill den JSON-Block automatisch.

#### Schritt 3: In EasyQuill einfügen & sofort öffnen
1. Kopiere die JSON-Antwort der KI in die Zwischenablage.
2. Klicke im Dialog **✨ KI-Prompt & Import** bei Punkt 2 auf **Einfügen** (oder drücke `Strg+V`).
3. Klicke auf **Importieren & öffnen**.
4. **Ergebnis:** EasyQuill speichert die Geschichte automatisch im Reiter **Geschichten**, weist **Zoe**/**Jil**, **Ersteller (`Robert`)** und **Datum** zu, setzt den **Seitenumbruch inkl. Seitennummer (`Seite 2 / 2`)** und öffnet sie direkt im Markdown-Editor!

---

### Direkter JSON-Datei-Import & Sammelband (PDF-Buch)
* **JSON importieren:** Über den Button **JSON importieren** in der Geschichten-Leiste lädst du eine gespeicherte `.json`-Datei direkt in den Geschichten-Reiter und weist alle enthaltenen Geschichten mit 1 Klick **Zoe** und/oder **Jil** zu.
* **Sammelband (PDF):** Über **📚 Sammelband (PDF)** wählst du mehrere Geschichten aus, vergibst einen Buchtitel (z. B. *„Zoes Geschichtenbuch“*) und erzeugst mit 1 Klick ein komplettes **PDF-Buch** mit **Deckblatt, Inhaltsverzeichnis und fortlaufenden Seitenzahlen**.
