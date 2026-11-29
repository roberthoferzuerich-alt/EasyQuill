import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  String? _userImagePath;
  double _userImageSize = 40.0;
  int _userImageTurns = 0;
  String? _geminiImagePath;
  double _geminiImageSize = 40.0;
  int _geminiImageTurns = 0;

  bool _hasImage(String? path) {
    if (path == null || path.isEmpty) return false;
    if (kIsWeb || path.startsWith('data:') || path.startsWith('http://') || path.startsWith('https://')) return true;
    try {
      return File(path).existsSync();
    } catch (_) {
      return false;
    }
  }

  Widget _buildImageWidget(String path, double size) {
    if (path.startsWith('data:') || path.startsWith('http://') || path.startsWith('https://') || kIsWeb) {
      return Image.network(path, width: size * 2, height: size * 2, fit: BoxFit.cover);
    }
    return Image.file(File(path), width: size * 2, height: size * 2, fit: BoxFit.cover);
  }

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _userImagePath = prefs.getString('user_image_path');
      _userImageSize = prefs.getDouble('user_image_size') ?? 40.0;
      _userImageTurns = prefs.getInt('user_image_turns') ?? 0;
      _geminiImagePath = prefs.getString('gemini_image_path');
      _geminiImageSize = prefs.getDouble('gemini_image_size') ?? 40.0;
      _geminiImageTurns = prefs.getInt('gemini_image_turns') ?? 0;
    });
  }

  Future<void> _showImageEditDialog(bool isUser) async {
    String? tempPath = isUser ? _userImagePath : _geminiImagePath;
    double tempSize = isUser ? _userImageSize : _geminiImageSize;
    int tempTurns = isUser ? _userImageTurns : _geminiImageTurns;

    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(isUser ? 'Profilbild für Robert bearbeiten' : 'Profilbild für Gemini bearbeiten'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Live-Vorschau
                    Container(
                      width: 160,
                      height: 160,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Colors.grey.withOpacity(0.1),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.amber.withOpacity(0.5), width: 2),
                      ),
                      child: _hasImage(tempPath)
                          ? ClipOval(
                              child: RotatedBox(
                                quarterTurns: tempTurns,
                                child: _buildImageWidget(tempPath!, tempSize),
                              ),
                            )
                          : Icon(
                              isUser ? Icons.person : Icons.smart_toy,
                              size: tempSize * 1.1,
                              color: isUser ? Colors.blueAccent : Colors.amber,
                            ),
                    ),
                    const SizedBox(height: 20),

                    // Bild auswähen / Drehen / Löschen in einem Wrap zur Vermeidung von Overflow
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        ElevatedButton.icon(
                          onPressed: () async {
                            try {
                              final pickerResult = await FilePicker.platform.pickFiles(
                                type: FileType.image,
                                withData: kIsWeb,
                              );
                              if (pickerResult != null) {
                                final singleFile = pickerResult.files.single;
                                String? selectedPath = singleFile.path;
                                if (selectedPath == null && singleFile.bytes != null) {
                                  selectedPath = 'data:image/png;base64,${base64Encode(singleFile.bytes!)}';
                                }
                                if (selectedPath != null) {
                                  setDialogState(() {
                                    tempPath = selectedPath;
                                  });
                                }
                              }
                            } catch (e) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('Fehler beim Auswählen: $e')),
                                );
                              }
                            }
                          },
                          icon: const Icon(Icons.photo_library),
                          label: const Text('Bild wählen'),
                        ),
                        if (tempPath != null) ...[
                          OutlinedButton.icon(
                            onPressed: () {
                              setDialogState(() {
                                tempTurns = (tempTurns + 1) % 4;
                              });
                            },
                            icon: const Icon(Icons.rotate_right, color: Colors.blue, size: 18),
                            label: const Text('Drehen', style: TextStyle(color: Colors.blue)),
                          ),
                          OutlinedButton.icon(
                            onPressed: () {
                              setDialogState(() {
                                tempPath = null;
                                tempTurns = 0;
                              });
                            },
                            icon: const Icon(Icons.restore, color: Colors.red, size: 18),
                            label: const Text('Löschen', style: TextStyle(color: Colors.red)),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 24),

                    // Schieberegler für Größe
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Größe anpassen:',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                    ),
                    Row(
                      children: [
                        const Icon(Icons.photo_size_select_large, size: 20, color: Colors.grey),
                        Expanded(
                          child: Slider(
                            value: tempSize,
                            min: 30.0,
                            max: 80.0,
                            activeColor: Colors.amber,
                            onChanged: (value) {
                              setDialogState(() {
                                tempSize = value;
                              });
                            },
                          ),
                        ),
                        Text('${tempSize.toStringAsFixed(0)} px'),
                      ],
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Abbrechen'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: const Text('Speichern', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ],
            );
          },
        );
      },
    );

    if (result == true) {
      setState(() {
        if (isUser) {
          _userImagePath = tempPath;
          _userImageSize = tempSize;
          _userImageTurns = tempTurns;
        } else {
          _geminiImagePath = tempPath;
          _geminiImageSize = tempSize;
          _geminiImageTurns = tempTurns;
        }
      });

      final prefs = await SharedPreferences.getInstance();
      if (isUser) {
        if (tempPath != null) {
          await prefs.setString('user_image_path', tempPath!);
        } else {
          await prefs.remove('user_image_path');
        }
        await prefs.setDouble('user_image_size', tempSize);
        await prefs.setInt('user_image_turns', tempTurns);
      } else {
        if (tempPath != null) {
          await prefs.setString('gemini_image_path', tempPath!);
        } else {
          await prefs.remove('gemini_image_path');
        }
        await prefs.setDouble('gemini_image_size', tempSize);
        await prefs.setInt('gemini_image_turns', tempTurns);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Über mich'), elevation: 0),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          const Text(
            'Das Entwickler-Team',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Colors.amber,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),

          // Karte für Robert
          Card(
            elevation: 3,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                children: [
                  GestureDetector(
                    onTap: () => _showImageEditDialog(true),
                    child: Tooltip(
                      message: 'Profilbild bearbeiten',
                      child: Stack(
                        alignment: Alignment.bottomRight,
                        children: [
                          CircleAvatar(
                            radius: _userImageSize,
                            backgroundColor: Colors.blueAccent,
                            child: _hasImage(_userImagePath)
                                ? ClipOval(
                                    child: RotatedBox(
                                      quarterTurns: _userImageTurns,
                                      child: _buildImageWidget(_userImagePath!, _userImageSize),
                                    ),
                                  )
                                : Icon(Icons.person, size: _userImageSize * 1.1, color: Colors.white),
                          ),
                          Container(
                            padding: const EdgeInsets.all(4),
                            decoration: const BoxDecoration(
                              color: Colors.amber,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.edit, size: 12, color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Robert Hofer',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    '75 Jahre alt, aus Zürich',
                    style: TextStyle(fontSize: 16),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Pensionierter Entwickler & Kopf hinter EasyQuill',
                    style: TextStyle(
                      fontSize: 14,
                      fontStyle: FontStyle.italic,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 20),

          // Karte für Gemini
          Card(
            elevation: 3,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                children: [
                  GestureDetector(
                    onTap: () => _showImageEditDialog(false),
                    child: Tooltip(
                      message: 'Profilbild bearbeiten',
                      child: Stack(
                        alignment: Alignment.bottomRight,
                        children: [
                          CircleAvatar(
                            radius: _geminiImageSize,
                            backgroundColor: Colors.amber,
                            child: _hasImage(_geminiImagePath)
                                ? ClipOval(
                                    child: RotatedBox(
                                      quarterTurns: _geminiImageTurns,
                                      child: _buildImageWidget(_geminiImagePath!, _geminiImageSize),
                                    ),
                                  )
                                : Icon(Icons.smart_toy, size: _geminiImageSize * 1.1, color: Colors.white),
                          ),
                          Container(
                            padding: const EdgeInsets.all(4),
                            decoration: const BoxDecoration(
                              color: Colors.blueAccent,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.edit, size: 12, color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Gemini',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'KI-Codierungs-Assistent',
                    style: TextStyle(fontSize: 16),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Dein treuer Pair-Programming Partner',
                    style: TextStyle(
                      fontSize: 14,
                      fontStyle: FontStyle.italic,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 30),
          const Divider(),
          const SizedBox(height: 20),

          Text(
            'EasyQuill ist eine smarte, mit viel Liebe zum Detail entwickelte Notizen-App.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 14,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}