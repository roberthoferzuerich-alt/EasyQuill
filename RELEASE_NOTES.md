# EasyQuill v2.0.2 🪶

Wichtiges Stabilitäts-Release für die **EasyQuill WebApp** (Speicher-Upgrade auf **IndexedDB**).

## 🐛 Behoben & Verbessert in v2.0.2

- 🗄️ **Kein `QuotaExceededError` mehr in der WebApp:** Notizen und eingebettete Bilder (`MarkdownImageStore`) werden im Browser jetzt in **IndexedDB (`easy_quill_db`)** statt im auf ~5 MB begrenzten `localStorage` gespeichert – damit passen auch viele bebilderte Gute-Nacht-Geschichten und große JSON-Importe problemlos in die WebApp.
- 🔄 **Automatische Migration:** Alle bereits vorhandenen Notizen und Bilder aus dem bisherigen Browser-Speicher werden beim ersten Öffnen automatisch und verlustfrei nach IndexedDB übernommen.

## 📲 Installation (Android)

1. Lade die Datei **`app-release.apk`** unten unter *Assets* herunter.
2. Öffne die APK auf deinem Android-Gerät und erlaube bei Bedarf die Installation aus dieser Quelle.
3. Fertig – alle Notizen bleiben zu 100 % lokal auf deinem Gerät.
