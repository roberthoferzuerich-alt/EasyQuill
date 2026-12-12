# EasyQuill v1.3.1 🪶

Verbesserungs-Release von **EasyQuill** für ein sauberes, schnelles Arbeiten mit **Bildern im Markdown-Editor** (besonders in der WebApp).

## ✨ Verbesserungen in v1.3.1

- 🖼️ **Kurze Bild-Verweise statt Base64-Textwand:** Eingefügte Bilder erscheinen im Markdown-Quelltext jetzt sauber als `![Bild](eqimg://bild_...)` statt als riesiger `data:image/png;base64,...`-Block.
- ✨ **Automatische Bereinigung bestehender Geschichten:** Bereits vorhandene Base64-Bilder in deinen Markdown-Notizen werden beim Öffnen automatisch in kurze `eqimg://`-Verweise umgewandelt – alle Bilder bleiben erhalten.
- 📄 **Volle Kompatibilität:** Vorschau, PDF-Export, HTML-Export und der **Android ↔ WebApp**-Transfer lösen `eqimg://`-Bilder automatisch auf.
- 💾 **5–10× kleinere Web-Bilder:** Zugeschnittene Bilder werden in der WebApp platzsparend als JPEG (Qualität 85) gespeichert.

## 📲 Installation (Android)

1. Lade die Datei **`app-release.apk`** unten unter *Assets* herunter.
2. Öffne die APK auf deinem Android-Gerät und erlaube bei Bedarf die Installation aus dieser Quelle.
3. Fertig – alle Notizen bleiben zu 100 % lokal auf deinem Gerät.
