# Master-Implementierungsplan: NutriPoints Erweiterungen

Alle 12 Erweiterungen werden in **4 aufeinander aufbauenden Phasen** umgesetzt. Nach jeder Phase laufen `flutter analyze` und `flutter test`, sodass die App jederzeit lauffähig und stabil bleibt.

---

## Phase 1: Fundament (Komfort, Datensicherheit & Releases)
*Schafft die Basis (Theme-Awareness, Backup, Release-Transparenz), auf der alle weiteren Features aufbauen.*

1. **Dark Mode**
   - `AppColors` & `AppTheme`: Ergänzung um ein abgestimmtes `darkTheme` (Material 3, Google Fonts Outfit, Kontraste).
   - `ThemeSettingsProvider`: Verwaltung von `ThemeMode` (`system`, `light`, `dark`) inkl. Persistenz in `LocalStorageService`.
   - `NutriPointsApp` (`main.dart`) & `ProfilScreen`: Reaktives Umschalten via `Consumer<ThemeSettingsProvider>` und Auswahl-Dialog im Profil.
2. **JSON-Backup & Wiederherstellung**
   - `LocalStorageService`: `exportAllDataAsJson()` und `importAllDataFromJson()` für alle Schlüssel (`np_*`: Tagebuch, Wasser, Gewicht, Profil, Schritte, Mahlzeitenfarben, Gamification, eigene Lebensmittel etc.).
   - `ProfilScreen`: Neue Sektion „Datensicherung“ zum Exportieren (JSON-Datei speichern) und Importieren (über das bereits eingebundene `file_picker` inkl. Validierung & Bestätigungsdialog).
3. **Release-Historie & Release-Prüfung**
   - Umsetzung nach dem einheitlichen Standard (`flutter-release-screen` Skill): `assets/md/releases.json`, `ReleaseScreen` im Profil-Menü, Web-Route (`#/releases` & `?view=releases`), `tool/check_release.dart` sowie Unit- & Widget-Tests.

---

## Phase 2: Schnelle Alltags-Features (Ernährung)
*Direkter täglicher Mehrwert beim Tracken.*

4. **Quick-Add & Favoriten**
   - `FoodSearchProvider` & `LocalStorageService`: Favoriten-Liste (Food-IDs / Custom-Foods) und „Zuletzt gegessen“-Historie.
   - `FoodSearchScreen`: Favoriten-Stern an jedem Lebensmittel, Filter-Tabs („Alle“, „Favoriten“, „Zuletzt“).
   - Neuer `QuickAddDialog`: Schnelleingabe von Name + Kalorien (+ optionale Makros) direkt ins Tagebuch ohne Produktsuche.
5. **Eigene Mahlzeiten & Rezepte (Templates)**
   - Neues Modell `MealTemplate` (Name, Zutaten-Liste als `FoodEntry`/Portionen, Gesamt-Makros) + `MealTemplateProvider`.
   - UI: Bestehende Mahlzeit aus dem Tagebuch mit 1 Klick „Als Vorlage speichern“, eigene Vorlagen verwalten/bearbeiten und komplett in eine Mahlzeit buchen.
6. **Intervallfasten-Timer (16:8, 14:10, 18:6, Custom)**
   - Neues Modell `FastingSession` + `FastingProvider` (aktiver Timer, gewählter Plan, Fasten-Historie, aktuelle Stoffwechsel-Phase).
   - UI: Kompakte Fasten-Karte im `HeuteScreen` + Detail-Screen (`FastingScreen`) mit kreisförmigem Fortschrittsring, Start/Stopp, Plan-Auswahl und Historie.

---

## Phase 3: Planung, Motivation & Tiefenanalyse
*Verknüpft Rezepte, Tagebuch und Fortschritt.*

7. **Wochenplaner & Einkaufsliste**
   - Neue Modelle `MealPlanDay` / `ShoppingItem` + `MealPlanProvider` & `ShoppingListProvider`.
   - UI: Wochenübersicht (Mo–So) zum Zuweisen von Rezepten/Vorlagen pro Mahlzeit und automatische Generierung einer kategorisierten, abhakbaren Einkaufsliste (erreichbar über `Entdecken` / `Tagebuch`).
8. **Abzeichen & Wochen-Challenges**
   - Ausbau von `GamificationProvider` um `Badge` (Meilensteine wie „7 Tage Wasserziel“, „Erste Vorlage“, „Fasten-Profi“) und rotierende `WeeklyChallenge`s mit Fortschrittsbalken.
   - UI: Erweiterung des Gamification-/NutriPoints-Dialogs bzw. eigener `AchievementsScreen`.
9. **Erweiterte Wochen- & Monats-Auswertungen**
   - Ausbau von `FortschrittScreen` (mit `fl_chart`): Zeitraum-Umschalter (7 Tage / 30 Tage), Kalorienbilanz-Balkendiagramm, Makro-Durchschnittsverteilung und Mikronährstoff-Ampel (Durchschnittswerte gegen Tagesziele).

---

## Phase 4: Plattform, Mehrsprachigkeit & Datenbank
*Tiefgreifende Infrastruktur-Upgrades am Ende, sobald alle Datenmodelle feststehen.*

10. **Lokale Erinnerungen (Notifications)**
    - Einbindung von `flutter_local_notifications` & `timezone` + `NotificationService` & `ReminderSettingsProvider`.
    - Profil-Einstellungen für Wasser-Intervall, Mahlzeiten-Erinnerung, Wiege-Erinnerung und Fasten-Ende.
11. **Mehrsprachigkeit (DE / FR / IT / EN)**
    - Einrichtung von `flutter_localizations`, `l10n.yaml` und ARB-Dateien (`app_de.arb`, `app_en.arb`, `app_fr.arb`, `app_it.arb`).
    - Sprachumschalter im Profil (`ThemeSettingsProvider` / `LocaleProvider`) und schrittweise Migration der Strings aus `app_strings.dart`.
12. **SQLite-Migration (`sqflite` / `drift`)**
    - Einführung einer lokalen SQLite-Datenbank mit Tabellen für alle Entitäten (`Journal`, `Water`, `Weight`, `Fasting`, `Templates`, `MealPlan`, `Shopping`).
    - Automatischer, einmaliger Migrations-Service, der bestehende `SharedPreferences`-Daten verlustfrei in SQLite überführt.

---

## Verifizierung pro Phase
- Statische Analyse: `flutter analyze` (0 Errors)
- Automatisierte Tests: `flutter test` (bestehende + neue Unit-/Widget-Tests für jedes neue Feature)
- Bei Phase 1 (Release-Screen): zusätzlich `dart run tool/check_release.dart`
