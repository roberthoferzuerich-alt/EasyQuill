import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';
import '../../../data/services/database_service.dart';
import '../../../data/services/web_file_download.dart';

class BackupsScreen extends StatefulWidget {
  const BackupsScreen({super.key});

  @override
  State<BackupsScreen> createState() => _BackupsScreenState();
}

class _BackupEntry {
  final File file;
  final DateTime modified;
  final int size;
  final bool isAuto;

  const _BackupEntry({
    required this.file,
    required this.modified,
    required this.size,
    required this.isAuto,
  });
}

class _BackupsScreenState extends State<BackupsScreen> {
  List<_BackupEntry> _backups = [];
  bool _isLoading = false;
  bool _autoBackupEnabled = true;
  int _autoBackupIntervalDays = DatabaseService.defaultAutoBackupIntervalDays;
  DateTime? _lastAutoBackup;

  @override
  void initState() {
    super.initState();
    _loadBackupsAndSettings();
  }

  Future<void> _loadBackupsAndSettings() async {
    setState(() => _isLoading = true);
    try {
      final autoEnabled = await DatabaseService.isAutoBackupEnabled();
      final intervalDays = await DatabaseService.getAutoBackupIntervalDays();
      final lastAuto = await DatabaseService.getLastAutoBackupTime();

      final entries = <_BackupEntry>[];
      if (!kIsWeb) {
        final list = await DatabaseService.getLocalBackups();
        for (final file in list) {
          final stat = await file.stat();
          final name = file.path.split('/').last.split('\\').last;
          entries.add(
            _BackupEntry(
              file: file,
              modified: stat.modified,
              size: stat.size,
              isAuto: name.startsWith('${DatabaseService.autoBackupPrefix}_'),
            ),
          );
        }
      }

      if (!mounted) return;
      setState(() {
        _autoBackupEnabled = autoEnabled;
        _autoBackupIntervalDays = intervalDays;
        _lastAutoBackup = lastAuto;
        _backups = entries;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Fehler beim Laden der Backups: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  String _formatDateTime(DateTime dt) {
    final y = dt.year;
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final h = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    final s = dt.second.toString().padLeft(2, '0');
    return '$d.$m.$y $h:$min:$s';
  }

  String _formatFileSize(int bytes) {
    if (bytes <= 0) return '0 B';
    const suffixes = ['B', 'KB', 'MB', 'GB'];
    var i = 0;
    double w = bytes.toDouble();
    while (w >= 1024 && i < suffixes.length - 1) {
      w /= 1024;
      i++;
    }
    return '${w.toStringAsFixed(1)} ${suffixes[i]}';
  }

  Future<void> _toggleAutoBackup(bool value) async {
    await DatabaseService.setAutoBackupEnabled(value);
    if (!mounted) return;
    setState(() => _autoBackupEnabled = value);
  }

  Future<void> _changeAutoBackupInterval(int days) async {
    await DatabaseService.setAutoBackupIntervalDays(days);
    if (!mounted) return;
    setState(() => _autoBackupIntervalDays = days);
  }

  Future<void> _createBackup() async {
    setState(() => _isLoading = true);
    try {
      final file = await DatabaseService.createLocalBackup();
      if (!mounted) return;
      await _loadBackupsAndSettings();
      if (!mounted) return;
      final filename = file.path.split('/').last.split('\\').last;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Backup erfolgreich erstellt: $filename')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Fehler beim Erstellen des Backups: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _restoreBackup(File file) async {
    final filename = file.path.split('/').last.split('\\').last;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Backup wiederherstellen?'),
        content: Text(
          'Alle aktuellen Notizen werden durch die Notizen aus dem Backup "$filename" überschrieben!\n\nDies kann nicht rückgängig gemacht werden.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text(
              'Wiederherstellen',
              style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );

    if (confirm == true) {
      if (!mounted) return;
      setState(() => _isLoading = true);
      try {
        final success = await DatabaseService.restoreBackup(file.path);
        if (!mounted) return;
        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Datenbank erfolgreich wiederhergestellt!'),
              duration: Duration(seconds: 4),
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Fehler beim Wiederherstellen der Datenbank.'),
            ),
          );
        }
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Fehler: $e')),
        );
      } finally {
        if (mounted) {
          setState(() => _isLoading = false);
        }
      }
    }
  }

  Future<void> _deleteBackup(File file) async {
    final filename = file.path.split('/').last.split('\\').last;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Backup löschen?'),
        content: Text(
          'Möchtest du das Backup "$filename" wirklich unwiderruflich löschen?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text(
              'Löschen',
              style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );

    if (confirm == true) {
      if (!mounted) return;
      setState(() => _isLoading = true);
      try {
        await DatabaseService.deleteBackup(file.path);
        if (!mounted) return;
        await _loadBackupsAndSettings();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Backup erfolgreich gelöscht.')),
        );
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Fehler beim Löschen des Backups: $e')),
        );
      } finally {
        if (mounted) {
          setState(() => _isLoading = false);
        }
      }
    }
  }

  Future<void> _shareBackup(File file) async {
    try {
      await Share.shareXFiles(
        [XFile(file.path)],
        subject: 'Easy Quill Datenbank-Backup',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Fehler beim Teilen des Backups: $e')),
      );
    }
  }

  Future<void> _exportBackupManual() async {
    try {
      final isMobile = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
      Uint8List? bytes;
      if (isMobile) {
        bytes = await DatabaseService.getBackupBytes();
      }

      final outputFile = await FilePicker.platform.saveFile(
        dialogTitle: 'Backup exportieren unter...',
        fileName: 'easy_quill_backup.isar',
        bytes: bytes,
      );

      if (outputFile != null) {
        if (!isMobile) {
          await DatabaseService.createBackup(outputFile);
        }
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Backup erfolgreich exportiert nach: $outputFile'),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Fehler beim Exportieren: $e')),
      );
    }
  }

  Future<void> _importBackupManual() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['isar'],
      );

      if (result != null && result.files.single.path != null) {
        final path = result.files.single.path!;

        if (!mounted) return;
        final confirm = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Backup importieren?'),
            content: const Text(
              'Alle aktuellen Notizen werden durch die Notizen aus dem ausgewählten Backup überschrieben!\n\nDies kann nicht rückgängig gemacht werden.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Abbrechen'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text(
                  'Importieren',
                  style: TextStyle(
                    color: Colors.red,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        );

        if (confirm == true) {
          if (!mounted) return;
          final success = await DatabaseService.restoreBackup(path);
          if (!mounted) return;
          if (success) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Datenbank erfolgreich wiederhergestellt!'),
                duration: Duration(seconds: 4),
              ),
            );
            _loadBackupsAndSettings();
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Fehler beim Wiederherstellen der Datenbank.'),
              ),
            );
          }
        }
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Fehler beim Importieren: $e')),
      );
    }
  }

  Future<void> _exportJsonBackup() async {
    setState(() => _isLoading = true);
    try {
      final jsonStr = await DatabaseService.exportNotesToJson();
      final bytes = Uint8List.fromList(utf8.encode(jsonStr));
      final now = DateTime.now();
      final fileName =
          'easy_quill_notes_${now.year}_${now.month.toString().padLeft(2, '0')}_${now.day.toString().padLeft(2, '0')}.json';

      if (kIsWeb) {
        await WebFileDownload.downloadBytes(
          bytes: bytes,
          fileName: fileName,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('JSON-Export „$fileName“ heruntergeladen.')),
          );
        }
        return;
      }

      final isMobile = Platform.isAndroid || Platform.isIOS;
      final outputFile = await FilePicker.platform.saveFile(
        dialogTitle: 'Notizen als JSON exportieren...',
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: ['json'],
        bytes: isMobile ? bytes : null,
      );

      if (outputFile != null && !isMobile) {
        await File(outputFile).writeAsBytes(bytes);
      }

      if (outputFile != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('JSON-Export erfolgreich gespeichert.')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Fehler beim JSON-Export: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _importJsonBackup() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
        withData: true,
      );
      if (result == null) return;

      final picked = result.files.single;
      String? jsonContent;
      if (picked.bytes != null) {
        jsonContent = utf8.decode(picked.bytes!);
      } else if (!kIsWeb && picked.path != null) {
        jsonContent = await File(picked.path!).readAsString();
      }
      if (jsonContent == null || jsonContent.trim().isEmpty) return;

      if (!mounted) return;
      final mode = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('JSON-Backup importieren'),
          content: const Text(
            'Möchtest du die Notizen aus der JSON-Datei zu deinen bestehenden Notizen hinzufügen oder alle aktuellen Notizen ersetzen?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Abbrechen'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, 'append'),
              child: const Text('Hinzufügen'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, 'replace'),
              child: const Text(
                'Alle ersetzen',
                style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      );

      if (mode == null || !mounted) return;
      setState(() => _isLoading = true);

      final count = await DatabaseService.importNotesFromJson(
        jsonContent,
        replaceExisting: mode == 'replace',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$count Notiz(en) erfolgreich importiert!')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Fehler beim JSON-Import: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Backup & Wiederherstellung'),
        elevation: 0,
      ),
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              // Info Banner / Erstellungs-Button
              if (!kIsWeb)
                Card(
                  margin: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  elevation: 2,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Icon(Icons.info_outline, color: themeColor, size: 28),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Text(
                                'Erstelle lokale Sicherheitskopien deiner Notizen. Diese werden sicher in der App gespeichert.',
                                style: TextStyle(fontSize: 13, height: 1.3),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: themeColor,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          onPressed: _createBackup,
                          icon: const Icon(Icons.backup),
                          label: const Text(
                            'Lokales Backup erstellen',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              // Automatische Backups Karte
              if (!kIsWeb)
                Card(
                  margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  elevation: 1,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: Colors.grey.withValues(alpha: 0.15)),
                  ),
                  child: Column(
                    children: [
                      SwitchListTile(
                        secondary: Icon(Icons.autorenew, color: themeColor),
                        title: const Text(
                          'Automatisches Backup',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          _lastAutoBackup != null
                              ? 'Behält die letzten ${DatabaseService.maxAutoBackups} Sicherungen.\nZuletzt: ${_formatDateTime(_lastAutoBackup!)}'
                              : 'Behält automatisch die letzten ${DatabaseService.maxAutoBackups} Sicherungen.',
                          style: const TextStyle(fontSize: 12),
                        ),
                        value: _autoBackupEnabled,
                        onChanged: _toggleAutoBackup,
                      ),
                      if (_autoBackupEnabled) ...[
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.schedule),
                          title: const Text('Intervall'),
                          trailing: DropdownButton<int>(
                            value: [1, 3, 7, 14].contains(_autoBackupIntervalDays)
                                ? _autoBackupIntervalDays
                                : 7,
                            underline: const SizedBox.shrink(),
                            items: const [
                              DropdownMenuItem(value: 1, child: Text('Täglich')),
                              DropdownMenuItem(value: 3, child: Text('Alle 3 Tage')),
                              DropdownMenuItem(value: 7, child: Text('Wöchentlich')),
                              DropdownMenuItem(value: 14, child: Text('Alle 14 Tage')),
                            ],
                            onChanged: (val) {
                              if (val != null) _changeAutoBackupInterval(val);
                            },
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

              // Backup Historie Header
              if (!kIsWeb) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Lokale Backups (${_backups.length})',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.refresh),
                        tooltip: 'Liste aktualisieren',
                        onPressed: _loadBackupsAndSettings,
                      ),
                    ],
                  ),
                ),
                if (_backups.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Column(
                      children: [
                        Icon(
                          Icons.backup_table_outlined,
                          size: 48,
                          color: Colors.grey.withValues(alpha: 0.5),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Keine lokalen Backups vorhanden.',
                          style: TextStyle(color: Colors.grey, fontSize: 14),
                        ),
                      ],
                    ),
                  )
                else
                  ..._backups.map((entry) {
                    final file = entry.file;
                    final filename = file.path.split('/').last.split('\\').last;
                    final date = entry.modified;
                    final size = entry.size;

                    return Card(
                      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                      elevation: 1,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                        side: BorderSide(
                          color: Colors.grey.withValues(alpha: 0.15),
                        ),
                      ),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        leading: CircleAvatar(
                          backgroundColor: themeColor.withValues(alpha: 0.1),
                          child: Icon(
                            entry.isAuto ? Icons.autorenew : Icons.storage,
                            color: themeColor,
                          ),
                        ),
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(
                                _formatDateTime(date),
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                            if (entry.isAuto)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: themeColor.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  'Auto',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: themeColor,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 4.0),
                          child: Text(
                            'Größe: ${_formatFileSize(size)}\nDatei: $filename',
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.grey,
                              height: 1.3,
                            ),
                          ),
                        ),
                        isThreeLine: true,
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(
                                Icons.settings_backup_restore,
                                color: Colors.blue,
                              ),
                              tooltip: 'Wiederherstellen',
                              onPressed: () => _restoreBackup(file),
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.share,
                                color: Colors.green,
                              ),
                              tooltip: 'Teilen',
                              onPressed: () => _shareBackup(file),
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.delete_outline,
                                color: Colors.red,
                              ),
                              tooltip: 'Löschen',
                              onPressed: () => _deleteBackup(file),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
              ],

              // Plattformunabhängiger JSON-Export & -Import
              Card(
                margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                elevation: 1,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: Colors.grey.withValues(alpha: 0.15)),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Padding(
                        padding:
                            EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        child: Text(
                          'Plattformunabhängiges JSON-Backup',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: Colors.grey,
                          ),
                        ),
                      ),
                      ListTile(
                        leading: const Icon(Icons.code, color: Colors.teal),
                        title: const Text('Alle Notizen als JSON exportieren...'),
                        subtitle: const Text(
                          'Datenbank-unabhängiges Format für langfristige Archivierung & Gerätewechsel',
                        ),
                        onTap: _exportJsonBackup,
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading:
                            const Icon(Icons.file_open, color: Colors.teal),
                        title: const Text('Notizen aus JSON importieren...'),
                        subtitle: const Text(
                          'JSON-Backup hinzufügen oder bestehende Notizen ersetzen',
                        ),
                        onTap: _importJsonBackup,
                      ),
                    ],
                  ),
                ),
              ),

              // Manuelle .isar Optionen Card
              if (!kIsWeb)
                Card(
                  margin: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  elevation: 1,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: Colors.grey.withValues(alpha: 0.15)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Padding(
                          padding:
                              EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          child: Text(
                            'Externe Datenbank-Sicherung (.isar)',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: Colors.grey,
                            ),
                          ),
                        ),
                        ListTile(
                          leading:
                              const Icon(Icons.upload_file, color: Colors.amber),
                          title: const Text('In externe Datei exportieren...'),
                          subtitle: const Text(
                            'Datenbank an einen Ort deiner Wahl speichern',
                          ),
                          onTap: _exportBackupManual,
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading:
                              const Icon(Icons.download, color: Colors.amber),
                          title: const Text('Aus externer Datei importieren...'),
                          subtitle:
                              const Text('Eine .isar-Datei vom Gerät laden'),
                          onTap: _importBackupManual,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),

          // Loading Overlay
          if (_isLoading)
            Container(
              color: Colors.black.withValues(alpha: 0.3),
              child: const Center(
                child: CircularProgressIndicator(),
              ),
            ),
        ],
      ),
    );
  }
}
