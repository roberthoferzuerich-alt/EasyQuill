# Swiss Radio App – Implementierungsplan

Eine Flutter-App für alle Schweizer Radiosender, angelehnt an die bereitgestellten Referenzbilder.

## Überblick

Die App zeigt alle Schweizer Radiosender gelistet und spielbar an – mit Drawer-Navigation, Favoriten, Top-20-Ansicht und einem integrierten Player.

---

## Proposed Changes

### 1. Abhängigkeiten (`pubspec.yaml`)

Neue Pakete:

| Paket | Zweck |
|---|---|
| `just_audio` | Audio-Streaming von Live-Radio-URLs |
| `audio_service` | Background Audio + Media Notifications |
| `cached_network_image` | Sender-Logos aus dem Netz cachen |
| `shared_preferences` | Favoriten lokal speichern |
| `http` | HTTP-Anfragen (optional für API) |
| `google_fonts` | Moderne Typografie (Inter) |
| `rxdart` | Reaktive State-Verwaltung |

---

### 2. Projektstruktur (`lib/`)

```
lib/
├── main.dart                    # Entry Point & MaterialApp
├── models/
│   └── radio_station.dart       # Datenmodell (Name, URL, Frequenz, Ort, Logo)
├── data/
│   └── swiss_stations.dart      # Vollständige Liste der Schweizer Sender
├── services/
│   ├── audio_service.dart       # just_audio Player-Service
│   └── favorites_service.dart   # SharedPreferences für Favoriten
├── providers/
│   └── radio_provider.dart      # ChangeNotifier für State-Mgmt
├── screens/
│   ├── home_screen.dart         # Hauptscreen mit Scaffold + Drawer
│   ├── all_stations_screen.dart # "Radiosender" – alle Sender
│   ├── top20_screen.dart        # "Top 20" Ansicht
│   └── favorites_screen.dart    # "Favoriten" Ansicht
├── widgets/
│   ├── app_drawer.dart          # Seitenmenü (wie Bild 1)
│   ├── station_list_tile.dart   # Listenzeile mit Logo, Name, Frequenz, Ort
│   ├── mini_player.dart         # Player-Bar am unteren Rand
│   └── station_logo.dart        # Gerundetes Logo Widget
└── theme/
    └── app_theme.dart           # Farben, Typografie
```

---

### 3. Design-System (`theme/app_theme.dart`)

Basierend auf den Referenzbildern:
- **Primärfarbe**: `#1565C0` (kräftiges Blau wie in der App)
- **Akzent**: Weiß / Hellgrau
- **Header-Drawer**: Blauer Header mit Radio-Logo und Schweizer Kreuz
- **Listen-Tiles**: Weißer Hintergrund, blaue Listener-Count-Badges
- **Bottom Player**: Blauer Balken mit aktuellem Sender

---

### 4. Daten – Schweizer Radiosender (`data/swiss_stations.dart`)

Vollständige Liste mit echten Streaming-URLs:

| Sender | Kategorie | Frequenz/Typ | Ort |
|---|---|---|---|
| SRF 3 | Top 20 | 105.6 FM | Basel |
| SRF Musikwelle | Top 20 | 531 AM | Basel |
| Radio Swiss Pop | Top 20 | Online | Bern |
| SRF 1 | Top 20 | Online | Bern |
| Vintage Radio | Top 20 | Online | Zürich |
| Radio Pilatus | Top 20 | 95.8 FM | Luzern |
| Radio Melody | Top 20 | 107.5 FM | St. Gallen |
| Radio 24 | Top 20 | 102.8 FM | Zürich |
| Radio Eviva | Top 20 | 106.0 FM | Zürich |
| Radio Argovia | Top 20 | 90.3 FM | Aarau |
| SRF 4 News | Top 20 | Online | Bern |
| Radio SRF Virus | Alle | Online | Zürich |
| Radio Central | Alle | 95.1 FM | Luzern |
| Radio Zürisee | Alle | 104.4 FM | Zürich |
| Energy Zürich | Alle | 100.3 FM | Zürich |
| Radio Neo1 | Alle | 98.4 FM | Bern |
| Radio Bern1 | Alle | 104.5 FM | Bern |
| Radio Basilisk | Alle | 107.3 FM | Basel |
| Radio Swiss Jazz | Alle | Online | Zürich |
| Radio Swiss Classic | Alle | Online | Zürich |
| Couleur 3 | Alle | 97.2 FM | Lausanne |
| La Première | Alle | Online | Lausanne |
| RSI Rete Uno | Alle | Online | Lugano |
| RSI Rete Due | Alle | Online | Lugano |
| ... und weitere |

---

### 5. Screens

#### `home_screen.dart`
- `Scaffold` mit `Drawer` (AppDrawer)
- Zeigt standardmäßig `Top20Screen`
- Enthält `MiniPlayer` als `bottomSheet`

#### `app_drawer.dart`
- Blauer Header mit Radio-Icon + Schweizer Kreuz
- Menüpunkte: Radiosender, Favoriten, Top 20
- Trennlinie, dann: Bewerten App, Aktie, Werbung entfernen
- Toggle-Switches: Automatische, Einschlaf-Timer
- Einstellungen

#### `station_list_tile.dart`
- Listener-Count-Badge (blaues Kästchen links)
- Gerundetes Sender-Logo
- Name (groß), Frequenz + Ort (klein)
- Favoriten-Stern rechts (outline / filled)
- `onTap` → Sender abspielen

#### `mini_player.dart`
- Blauer Balken am unteren Rand
- Sender-Logo + Name + aktuelle Info
- Play/Pause Button
- "Wählen Sie einen Radiosender" wenn kein Sender aktiv

---

## Technische Entscheidungen

> [!IMPORTANT]
> **Audio-Streaming**: `just_audio` unterstützt HLS- und direkte MP3-Stream-URLs. Für Swiss Radio werden öffentlich verfügbare Stream-URLs der SRG SSR und privater Sender genutzt.

> [!NOTE]
> **State Management**: `Provider` (ChangeNotifier) – einfach und ausreichend für diese App-Größe.

> [!WARNING]
> **Internet-Berechtigung**: Für Android muss `INTERNET` in `AndroidManifest.xml` aktiviert sein. Für iOS muss in `Info.plist` `NSAllowsArbitraryLoads` gesetzt werden.

---

## Open Questions

1. **Zielplattform**: Android, iOS oder beides? (Betrifft Berechtigungskonfiguration)
2. **API oder lokale Daten**: Sollen Sender-Daten von einer API (z.B. radio-browser.info) geladen werden, oder reicht eine fest eingebettete Liste?
3. **Listener-Counts**: Die Zahlen im Bild (12K, 8.7K etc.) – sollen diese aus einer API kommen oder werden sie als statische Popularitätswerte angezeigt?

---

## Verification Plan

### Automated Tests
- `flutter analyze` – Statische Analyse
- `flutter test` – Unit Tests für RadioStation-Modell und FavoritesService

### Manual Verification
- App auf Android-Emulator oder physisches Gerät starten
- Stream eines Senders (z.B. SRF 3) testen
- Favoriten hinzufügen/entfernen und App-Neustart prüfen
- Drawer-Navigation zwischen allen Screens testen
