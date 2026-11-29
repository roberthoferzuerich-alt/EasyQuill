import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../main.dart';
import 'backups_screen.dart';
import 'widget_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _isDarkMode = false;
  bool _isGridView = true;
  int _sortMode = 0;
  String _defaultEditor = 'ask'; // 'ask', 'quill', 'markdown'
  String _defaultFontFamily = 'Standard';
  String _themeColor = 'Amber';
  String _dateFormat = 'DD.MM.YYYY';
  String _startOfWeek = 'monday';

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _isDarkMode = prefs.getBool('isDarkMode') ?? false;
      _isGridView = prefs.getBool('isGridView') ?? true;
      _sortMode = prefs.getInt('sortMode') ?? 0;
      _defaultEditor = prefs.getString('defaultEditor') ?? 'ask';
      _defaultFontFamily = prefs.getString('defaultFontFamily') ?? 'Standard';
      _themeColor = prefs.getString('themeColor') ?? 'Amber';
      _dateFormat = prefs.getString('dateFormat') ?? 'DD.MM.YYYY';
      _startOfWeek = prefs.getString('startOfWeek') ?? 'monday';
    });
  }

  Future<void> _saveBool(String key, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, value);
  }

  Future<void> _saveInt(String key, int value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(key, value);
  }

  Future<void> _saveString(String key, String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, value);
  }

  @override
  Widget build(BuildContext context) {
    final accentColor = Theme.of(context).colorScheme.primary;
    return Scaffold(
      appBar: AppBar(title: const Text('Einstellungen'), elevation: 0),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Text(
              'Erscheinungsbild',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: accentColor,
              ),
            ),
          ),
          SwitchListTile(
            title: const Text('Dunkelmodus (Dark Mode)'),
            subtitle: const Text('App im dunklen Design anzeigen'),
            activeThumbColor: accentColor,
            value: _isDarkMode,
            onChanged: (value) {
              setState(() => _isDarkMode = value);
              _saveBool('isDarkMode', value);
              themeNotifier.value = value; // App Theme sofort anpassen
            },
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Text(
              'Ansicht & Sortierung',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: accentColor,
              ),
            ),
          ),
          SwitchListTile(
            title: const Text('Rasteransicht (Grid) als Standard'),
            subtitle: const Text('Notizen nebeneinander als Kacheln anzeigen'),
            activeThumbColor: accentColor,
            value: _isGridView,
            onChanged: (value) {
              setState(() => _isGridView = value);
              _saveBool('isGridView', value);
            },
          ),
          ListTile(
            title: const Text('Standard-Sortierung'),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 4),
                const Text('Wie sollen Notizen sortiert werden?'),
                const SizedBox(height: 8),
                DropdownButton<int>(
                  isExpanded: true,
                  value: _sortMode,
                  underline: const SizedBox(),
                  items: const [
                    DropdownMenuItem(
                      value: 0,
                      child: Text('Neueste zuerst (Bearbeitet)'),
                    ),
                    DropdownMenuItem(
                      value: 1,
                      child: Text('Älteste zuerst (Bearbeitet)'),
                    ),
                    DropdownMenuItem(
                      value: 2,
                      child: Text('Neueste zuerst (Erstellt)'),
                    ),
                    DropdownMenuItem(
                      value: 3,
                      child: Text('Älteste zuerst (Erstellt)'),
                    ),
                    DropdownMenuItem(value: 4, child: Text('Name A-Z')),
                    DropdownMenuItem(value: 5, child: Text('Name Z-A')),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _sortMode = value);
                      _saveInt('sortMode', value);
                    }
                  },
                ),
              ],
            ),
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Text(
              'Editor',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: accentColor,
              ),
            ),
          ),
          ListTile(
            title: const Text('Neuer Notiz-Button (+)'),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 4),
                const Text('Aktion für den Plus-Button auf der Startseite'),
                const SizedBox(height: 8),
                DropdownButton<String>(
                  isExpanded: true,
                  value: _defaultEditor,
                  underline: const SizedBox(),
                  items: const [
                    DropdownMenuItem(
                      value: 'ask',
                      child: Text('Immer nachfragen'),
                    ),
                    DropdownMenuItem(
                      value: 'quill',
                      child: Text('Standard-Editor öffnen'),
                    ),
                    DropdownMenuItem(
                      value: 'markdown',
                      child: Text('Markdown-Editor öffnen'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _defaultEditor = value);
                      _saveString('defaultEditor', value);
                    }
                  },
                ),
              ],
            ),
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Text(
              'Benutzerdefiniert',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: accentColor,
              ),
            ),
          ),
          ListTile(
            title: const Text('Bearbeitungseinstellungen'),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 4),
                const Text('Standard-Schriftart für neue Notizen'),
                const SizedBox(height: 8),
                DropdownButton<String>(
                  isExpanded: true,
                  value: _defaultFontFamily,
                  underline: const SizedBox(),
                  items: const [
                    DropdownMenuItem(value: 'Standard', child: Text('Standard')),
                    DropdownMenuItem(value: 'Schreibmaschine', child: Text('Schreibmaschine')),
                    DropdownMenuItem(value: 'Handschrift', child: Text('Handschrift')),
                    DropdownMenuItem(value: 'Serif', child: Text('Serif')),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _defaultFontFamily = value);
                      _saveString('defaultFontFamily', value);
                    }
                  },
                ),
              ],
            ),
          ),
          ListTile(
            title: const Text('Erscheinungsbild'),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 4),
                const Text('Globale Design-Farbe der App'),
                const SizedBox(height: 8),
                DropdownButton<String>(
                  isExpanded: true,
                  value: _themeColor,
                  underline: const SizedBox(),
                  items: const [
                    DropdownMenuItem(value: 'Amber', child: Text('Amber (Gelb)')),
                    DropdownMenuItem(value: 'Blau', child: Text('Blau')),
                    DropdownMenuItem(value: 'Grün', child: Text('Grün')),
                    DropdownMenuItem(value: 'Lila', child: Text('Lila')),
                    DropdownMenuItem(value: 'Rot', child: Text('Rot')),
                    DropdownMenuItem(value: 'Orange', child: Text('Orange')),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _themeColor = value);
                      _saveString('themeColor', value);
                      themeColorNotifier.value = getColorFromName(value);
                    }
                  },
                ),
              ],
            ),
          ),
          ListTile(
            title: const Text('Datumsformat'),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 4),
                const Text('Format für Datumsanzeigen (z.B. Erinnerungen)'),
                const SizedBox(height: 8),
                DropdownButton<String>(
                  isExpanded: true,
                  value: _dateFormat,
                  underline: const SizedBox(),
                  items: const [
                    DropdownMenuItem(value: 'DD.MM.YYYY', child: Text('TT.MM.JJJJ (z.B. 19.06.2026)')),
                    DropdownMenuItem(value: 'YYYY-MM-DD', child: Text('JJJJ-MM-TT (z.B. 2026-06-19)')),
                    DropdownMenuItem(value: 'MM/DD/YYYY', child: Text('MM/TT/JJJJ (z.B. 06/19/2026)')),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _dateFormat = value);
                      _saveString('dateFormat', value);
                    }
                  },
                ),
              ],
            ),
          ),
          ListTile(
            title: const Text('Start der Woche'),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 4),
                const Text('Erster Wochentag im Kalender'),
                const SizedBox(height: 8),
                DropdownButton<String>(
                  isExpanded: true,
                  value: _startOfWeek,
                  underline: const SizedBox(),
                  items: const [
                    DropdownMenuItem(value: 'monday', child: Text('Montag')),
                    DropdownMenuItem(value: 'sunday', child: Text('Sonntag')),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _startOfWeek = value);
                      _saveString('startOfWeek', value);
                    }
                  },
                ),
              ],
            ),
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Text(
              'Backup & Wiederherstellung',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: accentColor,
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.backup_outlined),
            title: const Text('Backup & Wiederherstellung'),
            subtitle: const Text('Lokale Backups verwalten, importieren und exportieren'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const BackupsScreen()),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.palette_outlined),
            title: const Text('Hintergrund-Widgets'),
            subtitle: const Text('Eigene Hintergrund-Vorlagen mit Mustern und Deckkraft erstellen'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const WidgetScreen()),
              );
            },
          ),
        ],
      ),
    );
  }
}
