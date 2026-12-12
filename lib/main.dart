import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'data/services/database_service.dart';
import 'data/services/markdown_image_store.dart';
import 'data/services/notification_service.dart';
import 'data/services/pin_lock_service.dart';
import 'features/editor/screens/editor_screen.dart';
import 'features/editor/screens/markdown_editor_screen.dart';
import 'features/help/screens/user_manual_screen.dart';
import 'features/home/screens/home_screen.dart';
import 'features/releases/screens/release_screen.dart';

import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;

// Globaler NavigatorKey für Deep-Links aus Push-Benachrichtigungen
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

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

Future<void> openNoteById(int noteId) async {
  final navState = appNavigatorKey.currentState;
  final navContext = appNavigatorKey.currentContext;
  if (navState == null || navContext == null) return;

  final notes = await DatabaseService().getAllNotes();
  final matching = notes.where((n) => n.id == noteId && !n.isDeleted);
  if (matching.isEmpty) return;

  final note = matching.first;
  if (note.isLocked) {
    if (!navContext.mounted) return;
    final ok = await PinLockService.promptAndVerifyPin(navContext);
    if (!ok) return;
  }

  navState.push(
    MaterialPageRoute(
      builder: (_) => note.isMarkdown
          ? MarkdownEditorScreen(note: note)
          : EditorScreen(note: note),
    ),
  );
}

void main() async {
  // Sicherstellen, dass die Flutter-Bindings bereit sind,
  // da wir asynchron die Datenbank laden, bevor die UI zeichnet.
  WidgetsFlutterBinding.ensureInitialized();

  // Isar Datenbank & Markdown-Bildspeicher initialisieren
  await DatabaseService.initialize();
  await MarkdownImageStore.initialize();

  // Lokale Benachrichtigungen für Erinnerungen initialisieren & synchronisieren
  await NotificationService.initialize(onNotificationTap: openNoteById);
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

  WidgetsBinding.instance.addPostFrameCallback((_) {
    final pendingId = NotificationService.consumePendingNoteId();
    if (pendingId != null) {
      openNoteById(pendingId);
    }
  });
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
              navigatorKey: appNavigatorKey,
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
              onGenerateInitialRoutes: (String initialRoute) {
                final normalized = initialRoute.toLowerCase();
                final viewParam = Uri.base.queryParameters['view']
                    ?.toLowerCase();
                final isReleases =
                    normalized == '/releases' ||
                    normalized.startsWith('/releases?') ||
                    viewParam == 'releases';
                final isManual =
                    normalized == '/manual' ||
                    normalized.startsWith('/manual?') ||
                    viewParam == 'manual';
                if (isReleases) {
                  return [
                    MaterialPageRoute(
                      settings: const RouteSettings(name: '/'),
                      builder: (_) => const HomeScreen(),
                    ),
                    MaterialPageRoute(
                      settings: const RouteSettings(name: '/releases'),
                      builder: (_) => const ReleaseScreen(),
                    ),
                  ];
                }
                if (isManual) {
                  return [
                    MaterialPageRoute(
                      settings: const RouteSettings(name: '/'),
                      builder: (_) => const HomeScreen(),
                    ),
                    MaterialPageRoute(
                      settings: const RouteSettings(name: '/manual'),
                      builder: (_) => const UserManualScreen(),
                    ),
                  ];
                }
                return [
                  MaterialPageRoute(
                    settings: const RouteSettings(name: '/'),
                    builder: (_) => const HomeScreen(),
                  ),
                ];
              },
              onGenerateRoute: (RouteSettings settings) {
                final name = (settings.name ?? '/').toLowerCase();
                if (name == '/releases' || name.startsWith('/releases?')) {
                  return MaterialPageRoute(
                    settings: settings,
                    builder: (_) => const ReleaseScreen(),
                  );
                }
                if (name == '/manual' || name.startsWith('/manual?')) {
                  return MaterialPageRoute(
                    settings: settings,
                    builder: (_) => const UserManualScreen(),
                  );
                }
                return MaterialPageRoute(
                  settings: settings,
                  builder: (_) => const HomeScreen(),
                );
              },
            );
          },
        );
      },
    );
  }
}
