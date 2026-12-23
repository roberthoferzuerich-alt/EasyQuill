Plan: Benutzerdefinierte Farben für Mahlzeiten
Damit du im Tagebuch und auf der Ernährungsseite die Panels für Frühstück, Mittagessen, Abendessen und Snacks farblich anpassen kannst, schlage ich folgenden Architektur-Entwurf vor:

1. Neue Logik & Speicherung (State)
LocalStorageService (Erweiterung): Wir fügen Methoden hinzu, um eine Map von Farbwerten (als Integer, z. B. 0xFFE6F3EE) in den shared_preferences zu speichern und zu laden.
ThemeSettingsProvider (Neu): Ein komplett neuer State-Provider, der die 4 ausgewählten Farben (für Frühstück, Mittagessen, Abendessen, Snacks) im RAM hält und Änderungen sofort per notifyListeners() an die Oberfläche funkt. Diesen binden wir in die main.dart ein.
2. Einstellungsseite anpassen (UI)
In der profil_screen.dart fügen wir einen neuen Menüpunkt "Design & Farben" oder "Mahlzeiten-Farben anpassen" hinzu.
Dieser öffnet einen neuen Screen (z.B. meal_colors_screen.dart), auf dem du für jede der 4 Mahlzeiten aus einer Palette von schönen, pastelligen Akzentfarben (oder per ColorPicker) eine Farbe auswählen kannst.
3. Ernährungs- und Tagebuch-Screens anpassen
In heute_screen.dart und tagebuch_screen.dart greifen wir bei der Erstellung der "Mahlzeiten-Karten" (bisher CustomCard mit Standard-Farbe AppColors.surface oder Hintergrund) auf den neuen ThemeSettingsProvider zu.
Wenn eine Farbe gesetzt ist, wird diese als Hintergrundfarbe der Karte verwendet. Andernfalls wird auf den bisherigen Standardwert zurückgegriffen.
Möchtest du, dass ich diesen Plan so umsetze? Sobald du zustimmst, fange ich mit den Datenbank-/State-Anpassungen an!