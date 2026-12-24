# EasyQuill v2.1.0 🪶

Neues Funktions-Release von **EasyQuill** mit **1-Klick Heimnetz-Sync über deinen Raspberry Pi (`/tmp`)** — komplett ohne Cloud!

## ✨ Neuerungen in v2.1.0

- 🏠 **Heimnetz-Sync (Raspberry Pi `/tmp`):** Direkt unter *☰ → Android ↔ WebApp kopieren* kannst du jetzt deine Raspberry-Pi-URL (und optional einen PIN/Token) hinterlegen und Beiträge per 1-Klick **„An Raspberry Pi senden“** oder **„Vom Raspberry Pi laden“**.
- 🐍 **Fertiger Python-Sync-Server:** Im Ordner `server/easyquill_pi_sync.py` liegt der fertige, leichtgewichtige Python-3-Server (ohne Fremdabhängigkeiten), der die Daten atomar in `/tmp/easyquill_sync.json` speichert – inkl. Kurzanleitung in `server/README_RASPBERRY_PI.md`.
- 📲 **Android-Netzwerkfreigabe:** `INTERNET` und lokales `http://` im Heimnetz (`usesCleartextTraffic`) sind jetzt direkt in der Release-APK aktiviert.

## 📲 Installation (Android)

1. Lade die Datei **`app-release.apk`** unten unter *Assets* herunter.
2. Öffne die APK auf deinem Android-Gerät und erlaube bei Bedarf die Installation aus dieser Quelle.
3. Fertig – alle Notizen bleiben zu 100 % lokal auf deinem Gerät.
