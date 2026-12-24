# EasyQuill Raspberry Pi `/tmp` Heimnetz-Sync

Mit diesem kleinen Python-Server (ohne Fremdabhängigkeiten) tauscht du deine EasyQuill-Beiträge per **1-Klick** über `/tmp/easyquill_sync.json` auf deinem Raspberry Pi zwischen **PC (WebApp)** und **Android-Tablet** aus — zu 100 % privat im eigenen WLAN.

## 1. Skript auf den Raspberry Pi kopieren & starten

```bash
# Skript z. B. per scp auf den Raspberry Pi kopieren:
scp server/easyquill_pi_sync.py pi@raspberrypi.local:~/

# Auf dem Raspberry Pi starten (optional mit eigenem PIN/Token):
python3 ~/easyquill_pi_sync.py --port 8765 --token 1234
```

Der Server speichert alle übertragenen Daten automatisch in **`/tmp/easyquill_sync.json`**.

## 2. In EasyQuill verbinden (PC & Tablet)

1. Öffne **☰ → Android ↔ WebApp kopieren**.
2. Trage unter **Heimnetz-Sync (Raspberry Pi `/tmp`)** ein:
   - **Server-URL:** `http://<IP-deines-Pi>:8765` (z. B. `http://192.168.1.50:8765`)
   - **PIN / Token:** `1234` *(falls gesetzt)*
3. Auf dem Quellgerät **„An Raspberry Pi senden“** klicken.
4. Auf dem Zielgerät **„Vom Raspberry Pi laden“** klicken → Beiträge prüfen → **Übernehmen**!

## Hinweis für HTTPS (GitHub Pages WebApp)

Da `https://roberthoferzuerich-alt.github.io/EasyQuill/` über **HTTPS** läuft, blockieren manche Browser direkte `http://`-Anfragen ins lokale Netz (*Mixed Content*). Zwei einfache Lösungen:

- **Empfohlen (HTTPS auf dem Pi):** Einmalig ein lokales Zertifikat erzeugen und mit `--cert`/`--key` starten:
  ```bash
  openssl req -x509 -newkey rsa:2048 -keyout key.pem -out cert.pem -days 3650 -nodes -subj "/CN=raspberrypi.local"
  python3 ~/easyquill_pi_sync.py --port 8765 --token 1234 --cert cert.pem --key key.pem
  ```
  *(Im Browser einmalig `https://<IP-deines-Pi>:8765/health` öffnen und das eigene Heimnetz-Zertifikat akzeptieren.)*
- **Alternativ im Browser:** In Chrome/Edge für `roberthoferzuerich-alt.github.io` unter *Website-Einstellungen → Unsichere Inhalte* auf **Zulassen** stellen.
