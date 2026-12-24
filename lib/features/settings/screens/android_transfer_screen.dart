import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../../data/models/note_model.dart';
import '../../../data/services/database_service.dart';
import '../../../data/services/pi_sync_service.dart';
import '../../../data/services/web_file_download.dart';

class AndroidTransferScreen extends StatefulWidget {
  const AndroidTransferScreen({super.key});

  @override
  State<AndroidTransferScreen> createState() => _AndroidTransferScreenState();
}

class _AndroidTransferScreenState extends State<AndroidTransferScreen> {
  final DatabaseService _databaseService = DatabaseService();
  final TextEditingController _pasteController = TextEditingController();
  final TextEditingController _piUrlController = TextEditingController();
  final TextEditingController _piTokenController = TextEditingController();

  List<NoteModel> _parsedNotes = [];
  final Set<int> _selectedIndices = {};
  final Set<int> _duplicateIndices = {};
  bool _isBusy = false;
  String? _statusError;

  @override
  void initState() {
    super.initState();
    _loadPiConfig();
  }

  Future<void> _loadPiConfig() async {
    final cfg = await PiSyncService.loadConfig();
    if (!mounted) return;
    _piUrlController.text = cfg.url;
    _piTokenController.text = cfg.token;
  }

  @override
  void dispose() {
    _pasteController.dispose();
    _piUrlController.dispose();
    _piTokenController.dispose();
    super.dispose();
  }

  Future<void> _uploadToRaspberryPi() async {
    final url = _piUrlController.text.trim();
    final token = _piTokenController.text.trim();
    if (url.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Bitte zuerst die Raspberry-Pi-URL eingeben (z. B. http://192.168.1.50:8765).',
          ),
        ),
      );
      return;
    }

    setState(() {
      _isBusy = true;
      _statusError = null;
    });
    try {
      await PiSyncService.saveConfig(url: url, token: token);
      final jsonStr = await DatabaseService.exportNotesToJson();
      final result = await PiSyncService.uploadJson(
        baseUrl: url,
        jsonPayload: jsonStr,
        token: token,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${result.count} ${result.count == 1 ? 'Beitrag' : 'Beiträge'} in ${result.savedTo} auf dem Raspberry Pi gespeichert!',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Pi-Sync Senden fehlgeschlagen: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _downloadFromRaspberryPi() async {
    final url = _piUrlController.text.trim();
    final token = _piTokenController.text.trim();
    if (url.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Bitte zuerst die Raspberry-Pi-URL eingeben (z. B. http://192.168.1.50:8765).',
          ),
        ),
      );
      return;
    }

    setState(() {
      _isBusy = true;
      _statusError = null;
    });
    try {
      await PiSyncService.saveConfig(url: url, token: token);
      final jsonStr = await PiSyncService.downloadJson(
        baseUrl: url,
        token: token,
      );
      if (!mounted) return;
      await _loadFromJsonString(jsonStr, sourceLabel: 'Raspberry Pi (/tmp)');
    } catch (e) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Pi-Sync Laden fehlgeschlagen: $e')),
      );
    }
  }

  String _noteFingerprint(NoteModel n) {
    final body = n.isMarkdown
        ? n.markdownText.trim()
        : n.toQuillDocument().toPlainText().trim();
    return '${n.title.trim().toLowerCase()}|${n.isMarkdown}|$body';
  }

  Future<void> _loadFromJsonString(String rawJson, {String? sourceLabel}) async {
    final trimmed = rawJson.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _statusError = 'Der eingefügte Inhalt ist leer.';
      });
      return;
    }

    setState(() {
      _isBusy = true;
      _statusError = null;
    });

    try {
      final parsed = DatabaseService.parseNotesFromJson(trimmed);
      if (parsed.isEmpty) {
        if (!mounted) return;
        setState(() {
          _parsedNotes = [];
          _selectedIndices.clear();
          _duplicateIndices.clear();
          _statusError = 'Keine Beiträge in den Daten gefunden.';
        });
        return;
      }

      final existingNotes = await _databaseService.getAllNotes();
      final existingFingerprints = existingNotes
          .where((n) => !n.isDeleted)
          .map(_noteFingerprint)
          .toSet();

      final duplicates = <int>{};
      final selected = <int>{};
      for (var i = 0; i < parsed.length; i++) {
        if (existingFingerprints.contains(_noteFingerprint(parsed[i]))) {
          duplicates.add(i);
        } else {
          selected.add(i);
        }
      }

      if (!mounted) return;
      setState(() {
        _parsedNotes = parsed;
        _duplicateIndices
          ..clear()
          ..addAll(duplicates);
        _selectedIndices
          ..clear()
          ..addAll(selected);
        _statusError = null;
      });

      if (sourceLabel != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${parsed.length} ${parsed.length == 1 ? 'Beitrag' : 'Beiträge'} aus $sourceLabel geladen.',
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _parsedNotes = [];
        _selectedIndices.clear();
        _duplicateIndices.clear();
        _statusError =
            'Ungültiges Format: Bitte eine EasyQuill JSON-Exportdatei oder einen mit „Für WebApp kopieren“ erstellten Text verwenden.';
      });
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _pickJsonFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
        withData: true,
      );
      if (result == null) return;

      final picked = result.files.single;
      String? content;
      if (picked.bytes != null) {
        content = utf8.decode(picked.bytes!);
      } else if (!kIsWeb && picked.path != null) {
        content = await File(picked.path!).readAsString();
      }
      if (content != null) {
        await _loadFromJsonString(content, sourceLabel: picked.name);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Fehler beim Öffnen der Datei: $e')),
      );
    }
  }

  Future<void> _pasteFromClipboard() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text ?? '';
      if (text.trim().isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Zwischenablage ist leer.')),
        );
        return;
      }
      _pasteController.text = text;
      await _loadFromJsonString(text, sourceLabel: 'Zwischenablage');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Direkter Zugriff auf die Zwischenablage nicht möglich – bitte füge den Text unten mit Strg+V ein.',
          ),
        ),
      );
    }
  }

  Future<void> _copySelectedToApp() async {
    if (_selectedIndices.isEmpty) return;
    setState(() => _isBusy = true);
    try {
      final toImport = _selectedIndices
          .where((i) => i >= 0 && i < _parsedNotes.length)
          .map((i) => _parsedNotes[i])
          .toList();
      final count = await DatabaseService.importSelectedNotes(toImport);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '$count ${count == 1 ? 'Beitrag wurde' : 'Beiträge wurden'} erfolgreich übernommen!',
          ),
        ),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Fehler beim Übernehmen: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _exportAllNotesAsJsonFile() async {
    setState(() => _isBusy = true);
    try {
      final jsonStr = await DatabaseService.exportNotesToJson();
      final bytes = Uint8List.fromList(utf8.encode(jsonStr));
      final now = DateTime.now();
      final prefix = kIsWeb ? 'easy_quill_webapp' : 'easy_quill_android';
      final fileName =
          '${prefix}_${now.year}_${now.month.toString().padLeft(2, '0')}_${now.day.toString().padLeft(2, '0')}.json';

      if (kIsWeb) {
        await WebFileDownload.downloadBytes(
          bytes: bytes,
          fileName: fileName,
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('JSON-Datei „$fileName“ heruntergeladen!')),
        );
      } else {
        final tempDir = await getTemporaryDirectory();
        final file = File('${tempDir.path}/$fileName');
        await file.writeAsBytes(bytes);
        await Share.shareXFiles(
          [XFile(file.path)],
          subject: 'EasyQuill Beiträge für WebApp/Android',
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Fehler beim Exportieren/Teilen: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _copyAllNotesToClipboard() async {
    setState(() => _isBusy = true);
    try {
      final jsonStr = await DatabaseService.exportNotesToJson();
      await Clipboard.setData(ClipboardData(text: jsonStr));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Alle Beiträge als JSON in die Zwischenablage kopiert!',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Fehler beim Kopieren: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  String _formatDate(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    return '$d.$m.${dt.year}';
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final newCount = _parsedNotes.length - _duplicateIndices.length;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Android ↔ WebApp kopieren',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        elevation: 0,
      ),
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Anleitung
              Card(
                elevation: 0,
                color: colorScheme.primaryContainer.withValues(alpha: 0.45),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.sync_alt,
                            color: colorScheme.primary,
                          ),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'Beiträge zwischen Android & WebApp kopieren',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        '• Exportieren: Speichere/teile alle Beiträge als JSON-Datei, kopiere sie in die Zwischenablage oder halte eine einzelne Notiz gedrückt → „Für Android/WebApp kopieren“.\n'
                        '• Übernehmen: Lade die JSON-Datei oder füge den kopierten Text auf dem Zielgerät ein, wähle die gewünschten Beiträge aus und übernimm sie 1:1 (inkl. Duplikat-Schutz).',
                        style: TextStyle(fontSize: 13, height: 1.4),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Heimnetz-Sync über Raspberry Pi (/tmp/easyquill_sync.json)
              Card(
                key: const Key('pi_sync_card'),
                elevation: 1,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.router_outlined,
                            color: colorScheme.primary,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'Heimnetz-Sync (Raspberry Pi /tmp)',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Speichert alle Beiträge direkt in /tmp/easyquill_sync.json auf deinem Raspberry Pi (Skript: server/easyquill_pi_sync.py) und lädt sie per 1-Klick auf dem Tablet oder PC.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        key: const Key('pi_sync_url_field'),
                        controller: _piUrlController,
                        decoration: const InputDecoration(
                          labelText: 'Raspberry Pi URL',
                          hintText: 'z. B. http://192.168.1.50:8765',
                          prefixIcon: Icon(Icons.dns_outlined, size: 19),
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        keyboardType: TextInputType.url,
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        key: const Key('pi_sync_token_field'),
                        controller: _piTokenController,
                        decoration: const InputDecoration(
                          labelText: 'PIN / Token (optional)',
                          hintText: 'Falls --token am Pi gesetzt ist',
                          prefixIcon: Icon(Icons.key_outlined, size: 19),
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        obscureText: true,
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          FilledButton.icon(
                            key: const Key('pi_sync_upload_button'),
                            onPressed: _isBusy ? null : _uploadToRaspberryPi,
                            icon: const Icon(Icons.cloud_upload_outlined, size: 18),
                            label: const Text('An Raspberry Pi senden'),
                          ),
                          OutlinedButton.icon(
                            key: const Key('pi_sync_download_button'),
                            onPressed: _isBusy ? null : _downloadFromRaspberryPi,
                            icon: const Icon(Icons.cloud_download_outlined, size: 18),
                            label: const Text('Vom Raspberry Pi laden'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Export-Karte: Auf ALLEN Plattformen (WebApp -> Android UND Android -> WebApp)
              Card(
                elevation: 1,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        kIsWeb
                            ? 'WebApp-Beiträge für Android exportieren'
                            : 'Android-Beiträge für WebApp bereitstellen',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          FilledButton.icon(
                            key: const Key('transfer_export_json_button'),
                            onPressed: _isBusy
                                ? null
                                : _exportAllNotesAsJsonFile,
                            icon: Icon(
                              kIsWeb ? Icons.download : Icons.share,
                              size: 18,
                            ),
                            label: Text(
                              kIsWeb
                                  ? 'Alle als JSON speichern'
                                  : 'Alle als JSON teilen',
                            ),
                          ),
                          OutlinedButton.icon(
                            key: const Key('transfer_copy_clipboard_button'),
                            onPressed: _isBusy
                                ? null
                                : _copyAllNotesToClipboard,
                            icon: const Icon(Icons.copy, size: 18),
                            label: const Text('In Zwischenablage kopieren'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Eingabe-Optionen (Datei oder Zwischenablage / Strg+V)
              Card(
                elevation: 1,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        kIsWeb
                            ? 'Beiträge aus Android übernehmen'
                            : 'Beiträge aus WebApp / Android übernehmen',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          FilledButton.icon(
                            key: const Key('transfer_pick_json_button'),
                            onPressed: _isBusy ? null : _pickJsonFile,
                            icon: const Icon(Icons.folder_open, size: 18),
                            label: const Text('JSON-Datei wählen'),
                          ),
                          FilledButton.tonalIcon(
                            key: const Key('transfer_paste_clipboard_button'),
                            onPressed: _isBusy ? null : _pasteFromClipboard,
                            icon: const Icon(Icons.content_paste, size: 18),
                            label: const Text('Aus Zwischenablage einfügen'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        key: const Key('transfer_paste_field'),
                        controller: _pasteController,
                        maxLines: 4,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Oder kopiertes JSON direkt einfügen (Strg+V)',
                          hintText: '{"format": "easy_quill_backup", ...}',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Align(
                        alignment: Alignment.centerRight,
                        child: OutlinedButton.icon(
                          key: const Key('transfer_parse_button'),
                          onPressed: _isBusy
                              ? null
                              : () => _loadFromJsonString(
                                    _pasteController.text,
                                    sourceLabel: 'Textfeld',
                                  ),
                          icon: const Icon(Icons.preview, size: 18),
                          label: const Text('Beiträge prüfen & anzeigen'),
                        ),
                      ),
                      if (_statusError != null) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.red.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: Colors.red.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Text(
                            _statusError!,
                            style: TextStyle(
                              color: Colors.red.shade700,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              // Vorschau & Einzelauswahl der geladenen Android-Beiträge
              if (_parsedNotes.isNotEmpty) ...[
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Gefundene Beiträge (${_parsedNotes.length})',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _selectedIndices
                            ..clear()
                            ..addAll(
                              List.generate(_parsedNotes.length, (i) => i),
                            );
                        });
                      },
                      child: const Text('Alle'),
                    ),
                    if (_duplicateIndices.isNotEmpty && newCount > 0)
                      TextButton(
                        onPressed: () {
                          setState(() {
                            _selectedIndices.clear();
                            for (var i = 0; i < _parsedNotes.length; i++) {
                              if (!_duplicateIndices.contains(i)) {
                                _selectedIndices.add(i);
                              }
                            }
                          });
                        },
                        child: const Text('Nur neue'),
                      ),
                    TextButton(
                      onPressed: () => setState(() => _selectedIndices.clear()),
                      child: const Text('Keine'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ...List.generate(_parsedNotes.length, (index) {
                  final note = _parsedNotes[index];
                  final isSelected = _selectedIndices.contains(index);
                  final isDuplicate = _duplicateIndices.contains(index);
                  final preview = note.isMarkdown
                      ? note.markdownText.trim()
                      : note.toQuillDocument().toPlainText().trim();

                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(
                        color: isSelected
                            ? colorScheme.primary
                            : colorScheme.outlineVariant.withValues(alpha: 0.5),
                        width: isSelected ? 1.5 : 1,
                      ),
                    ),
                    child: CheckboxListTile(
                      value: isSelected,
                      activeColor: colorScheme.primary,
                      onChanged: (checked) {
                        setState(() {
                          if (checked == true) {
                            _selectedIndices.add(index);
                          } else {
                            _selectedIndices.remove(index);
                          }
                        });
                      },
                      secondary: CircleAvatar(
                        radius: 16,
                        backgroundColor: Color(note.backgroundColor),
                        child: Icon(
                          note.isMarkdown ? Icons.code : Icons.notes,
                          size: 16,
                          color:
                              Color(note.backgroundColor).computeLuminance() <
                                  0.5
                              ? Colors.white
                              : Colors.black87,
                        ),
                      ),
                      title: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            note.title.isEmpty ? 'Unbenannte Notiz' : note.title,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: colorScheme.secondaryContainer,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              note.isMarkdown ? 'Markdown' : 'Rich-Text',
                              style: TextStyle(
                                fontSize: 10.5,
                                color: colorScheme.onSecondaryContainer,
                              ),
                            ),
                          ),
                          if (isDuplicate)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.orange.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'Bereits vorhanden',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.orange.shade800,
                                ),
                              ),
                            ),
                        ],
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '${_formatDate(note.updatedAt)}${preview.isNotEmpty ? ' · $preview' : ''}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 12),
                FilledButton.icon(
                  key: const Key('transfer_import_selected_button'),
                  onPressed: _selectedIndices.isEmpty || _isBusy
                      ? null
                      : _copySelectedToApp,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  icon: const Icon(Icons.download_done),
                  label: Text(
                    _selectedIndices.isEmpty
                        ? 'Mindestens einen Beitrag auswählen'
                        : '${_selectedIndices.length} ${_selectedIndices.length == 1 ? 'Beitrag' : 'Beiträge'} übernehmen',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ],
          ),
          if (_isBusy)
            Container(
              color: Colors.black.withValues(alpha: 0.25),
              child: const Center(child: CircularProgressIndicator()),
            ),
        ],
      ),
    );
  }
}
