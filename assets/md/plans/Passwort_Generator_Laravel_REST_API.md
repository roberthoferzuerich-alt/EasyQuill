# 🔐 Implementierungsplan: Lokaler Passwort-Generator (Laravel + REST-API)

Ein schlankes, blitzschnelles **Laravel-Projekt** (lokal unter `C:\laragon\www\passwort-generator`, bereit für den **Raspberry Pi** unter `/var/www/passwort-generator`), das **ausschließlich im Heimnetz** erreichbar ist und zwei Welten perfekt vereint:

1. **Eine besonders einfache, ruhige Oberfläche für deine Frau** (kein Technik-Jargon, große Schrift, 1-Klick-Kopieren, klare deutsche Beschriftungen).
2. **Eine saubere REST-API** für deine Flutter-Apps, Skripte und Dario (im eingeklappten Bereich *„Für Technik & API“*).

---

## 1. Architektur & Sicherheitskonzept („Nur im lokalen Netz“)

```mermaid
flowchart LR
    A["Frau / Familie im WLAN<br/>(Handy, Tablet, PC)"] -->|HTTP im Heimnetz| B["Raspberry Pi (Nginx :8085)<br/>allow 192.168.1.0/24; deny all;"]
    C["Flutter-App / curl im WLAN"] -->|REST API JSON| B
    B --> D["Laravel Middleware<br/>EnsureLocalNetwork"]
    D -->|Prüft private IP| E["PasswordGeneratorService<br/>(PHP random_int, kein Speichern)"]
    F["Internet / Außenwelt"] -.->|Kein Port-Forwarding + 403| B
```

### Dreifache Absicherung:
1. **Router (Internet-Box):** Der Port (z. B. `8085`) wird **nicht** nach außen freigegeben.
2. **Nginx auf dem Raspberry Pi:** Zusätzliche Regel `allow 192.168.1.0/24; allow 127.0.0.1; deny all;` direkt im Webserver.
3. **Laravel-Middleware (`EnsureLocalNetwork`):** Prüft `request()->ip()` auf private LAN-Bereiche (`127.0.0.1`, `::1`, `192.168.0.0/16`, `10.0.0.0/8`, `172.16.0.0/12`). Jede andere IP erhält sofort `403 Forbidden`.
4. **Zero-Storage-Prinzip:** Es gibt **keine Datenbank** für Passwörter und kein Logging — generierte Passwörter werden niemals gespeichert.

---

## 2. Oberfläche (GUI) – Speziell für deine Frau gestaltet 🌸

Das Design verzichtet bewusst auf Fachbegriffe wie *Entropie*, *Regex* oder *UTF-8*:

### A. Drei große Schnellwahl-Buttons ganz oben
Mit einem einzigen Tipp entsteht sofort das passende Passwort:
- 🟢 **Einfach & Merkbar** *(Standard für den Alltag)*  
  Erzeugt merkbare deutsche Wort-Kombinationen mit Zahl & Zeichen, z. B.:  
  `Sonne-Berg-48-Blume!` *(super leicht am Handy abzutippen!)*
- 🔵 **Sicher für Shops & Konten**  
  16 Zeichen, gut lesbar — **ohne** verwechselbare Zeichen (`0/O`, `1/l/I`).
- 🟣 **Extra Stark (Bank & E-Mail)**  
  20 Zeichen mit Groß-/Kleinbuchstaben, Zahlen & Sonderzeichen.

### B. Großes, farbiges Passwort-Anzeigefeld
- Extra große, klare Schrift (Monospace mit eindeutiger `0` und `1`).
- **Farbliche Markierung** zur leichten Unterscheidung beim Abtippen:
  - Buchstaben in **Dunkelgrau/Schwarz**
  - Zahlen in **Blau**
  - Sonderzeichen in **Grün**
- **Einfache Stärke-Ampel** in Alltagssprache: *„Gut geschützt 👍“* / *„Sehr sicher 🛡️“*.

### C. Zwei große Haupt-Buttons
- **`📋 Kopieren`** → Zeigt sofort eine deutliche grüne Bestätigung: *„✅ Kopiert! Jetzt einfach im Feld einfügen.“*
- **`🔄 Neues Passwort`** → Erzeugt sofort eine neue Variante.

### D. Einfache Anpassung (optional darunter)
- Großer **Schieberegler für die Länge** (`8` bis `32` Zeichen)
- Drei verständliche Schalter:
  - `Zahlen einfügen (0–9)`
  - `Sonderzeichen einfügen (! ? #)`
  - `Ähnliche Zeichen weglassen (kein 0/O oder 1/l)` *(standardmäßig AN!)*

### E. Eingeklappter Bereich ganz unten: „⚙️ Für Robert (REST-API & Beispiele)“
- Standardmäßig zugeklappt, damit deine Frau niemals davon abgelenkt wird.
- Zeigt beim Aufklappen die fertige API-URL, Live-JSON-Vorschau und `curl`/Flutter-Beispiele.

---

## 3. REST-API Spezifikation (JSON)

Alle Endpunkte sind durch `EnsureLocalNetwork` geschützt und liefern JSON:

| Methode | Pfad | Beschreibung |
| :--- | :--- | :--- |
| `GET` / `POST` | `/api/v1/password` | Generiert 1 bis 20 Passwörter oder Passphrasen |
| `GET` | `/api/v1/health` | Prüft, ob der Dienst lokal erreichbar ist |

### Unterstützte Parameter für `/api/v1/password`:
- `preset`: `merkbar` | `standard` | `bank` *(optional – setzt sinnvolle Defaults)*
- `mode`: `random` *(Zeichen)* | `passphrase` *(deutsche Wörter)*
- `length`: `6`–`128` *(Standard: `16`)*
- `words`: `3`–`6` *(nur bei `mode=passphrase`, Standard: `3`)*
- `upper`: `1` / `0`
- `lower`: `1` / `0`
- `numbers`: `1` / `0`
- `symbols`: `1` / `0`
- `exclude_ambiguous`: `1` / `0` *(Standard: `1` – schließt `0, O, o, 1, l, I` aus)*
- `count`: `1`–`20` *(Standard: `1`)*

### Beispiel-Antwort:
```json
{
  "status": "ok",
  "mode": "passphrase",
  "passwords": [
    {
      "value": "Sonne-Karotte-48-Berg!",
      "length": 22,
      "strength": "sehr_stark",
      "strength_label": "Sehr sicher 🛡️",
      "entropy_bits": 68.4
    }
  ]
}
```

---

## 4. Geplante Projektstruktur (`C:\laragon\www\passwort-generator`)

| Datei | Aufgabe |
| :--- | :--- |
| `app/Http/Middleware/EnsureLocalNetwork.php` | Blockiert alle Zugriffe außerhalb privater LAN-IPs (`403`) |
| `app/Services/PasswordGeneratorService.php` | Kryptografisch sicherer Generator (`random_int()`), Wortliste für merkbare Passphrasen, Entropie- & Stärke-Berechnung |
| `app/Http/Controllers/PasswordController.php` | Bedient sowohl die Web-Oberfläche (`/`) als auch die REST-API (`/api/v1/password`) |
| `resources/views/password/index.blade.php` | Liebevolle, kontrastreiche, mobil- & tablet-freundliche Oberfläche für deine Frau |
| `routes/web.php` & `routes/api.php` | Routen mit `EnsureLocalNetwork`-Middleware |
| `tests/Feature/PasswordGeneratorApiTest.php` | Automatisierte Tests für API, Presets, Passphrasen und LAN-Sperre |
| `deploy/nginx-pi.conf` | Fertige Nginx-Konfiguration für deinen Raspberry Pi (Port `8085`, `allow 192.168.1.0/24; deny all;`) |

---

## 5. Verifizierungsplan

1. **Automatisierte Tests (`php artisan test`):**
   - Generierung von Zufalls-Passwörtern (alle Längen & Zeichenoptionen, Ausschluss von `0/O/1/l/I`).
   - Generierung von merkbaren deutschen Passphrasen.
   - Überprüfung, dass externe IP-Adressen (z. B. `8.8.8.8`) sauber mit `403 Forbidden` abgewiesen werden, während `127.0.0.1` und `192.168.1.x` mit `200 OK` durchkommen.
2. **Lokaler Test in Laragon:**
   - Aufruf im Browser (`http://passwort-generator.test` oder `http://localhost/passwort-generator/public`) + Test der 3 Schnellwahl-Buttons & Kopier-Funktion.
3. **Deployment auf dem Raspberry Pi:**
   - Eigenes Git-Repo (oder direkter Upload nach `/var/www/passwort-generator`), Nginx-Config aktivieren, und Lesezeichen/Startbildschirm-Icon auf dem Tablet & Handy deiner Frau anlegen (z. B. `http://192.168.1.xxx:8085` als **„🔐 Passwörter“**).
