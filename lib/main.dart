import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'data/services/database_service.dart';
import 'data/services/notification_service.dart';
import 'features/home/screens/home_screen.dart';

import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;

// Globaler Notifier für den Live-Wechsel zwischen Hell- und Dunkelmodus
final ValueNotifier<bool> themeNotifier = ValueNotifier(false);

// Globaler Notifier für den Live-Wechsel der Akzentfarbe
final ValueNotifier<Color> themeColorNotifier = ValueNotifier(Colors.amber);

Color getColorFromName(String name) {
  switch (name) {
    case 'Blau':
      return Colors.blue;
    case 'Grün':
      return Colors.green;
    case 'Lila':
      return Colors.purple;
    case 'Rot':
      return Colors.red;
    case 'Orange':
      return Colors.orange;
    case 'Amber':
    default:
      return Colors.amber;
  }
}

void main() async {
  // Sicherstellen, dass die Flutter-Bindings bereit sind,
  // da wir asynchron die Datenbank laden, bevor die UI zeichnet.
  WidgetsFlutterBinding.ensureInitialized();

  // Isar Datenbank initialisieren
  await DatabaseService.initialize();

  // Lokale Benachrichtigungen für Erinnerungen initialisieren & synchronisieren
  await NotificationService.initialize();
  final existingNotes = await DatabaseService().getAllNotes();
  await NotificationService.rescheduleAllReminders(existingNotes);

  // Automatisches Backup im Hintergrund prüfen (falls fällig)
  DatabaseService.runAutoBackupIfDue().catchError((_) => null);

  // Gespeichertes Theme laden
  final prefs = await SharedPreferences.getInstance();
  themeNotifier.value = prefs.getBool('isDarkMode') ?? false;

  final savedColor = prefs.getString('themeColor') ?? 'Amber';
  themeColorNotifier.value = getColorFromName(savedColor);

  runApp(const EasyQuillApp());
}

class EasyQuillApp extends StatelessWidget {
  const EasyQuillApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: themeNotifier,
      builder: (context, isDarkMode, child) {
        return ValueListenableBuilder<Color>(
          valueListenable: themeColorNotifier,
          builder: (context, themeColor, child) {
            return MaterialApp(
              title: 'EasyQuill',
              debugShowCheckedModeBanner: false,
              theme: ThemeData(
                useMaterial3: true,
                colorSchemeSeed: themeColor,
                brightness: Brightness.light,
              ),
              darkTheme: ThemeData(
                useMaterial3: true,
                colorSchemeSeed: themeColor,
                brightness: Brightness.dark,
              ),
              themeMode: isDarkMode ? ThemeMode.dark : ThemeMode.light,
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
                quill.FlutterQuillLocalizations.delegate,
              ],
              supportedLocales: const [Locale('de', 'DE'), Locale('en', 'US')],
              home: const HomeScreen(),
            );
          },
        );
      },
    );
  }
}
