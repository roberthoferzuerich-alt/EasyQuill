import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../theme/background_pattern_painter.dart';

class CustomBackgroundWidget {
  final String id;
  final String name;
  final int colorValue;
  final String pattern; // 'none', 'lines', 'grid', 'dots', 'music', 'cornell'
  final double opacity;

  CustomBackgroundWidget({
    required this.id,
    required this.name,
    required this.colorValue,
    required this.pattern,
    required this.opacity,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'colorValue': colorValue,
        'pattern': pattern,
        'opacity': opacity,
      };

  factory CustomBackgroundWidget.fromJson(Map<String, dynamic> json) => CustomBackgroundWidget(
        id: json['id'] as String,
        name: json['name'] as String,
        colorValue: json['colorValue'] as int,
        pattern: json['pattern'] as String,
        opacity: (json['opacity'] as num).toDouble(),
      );
}

class WidgetScreen extends StatefulWidget {
  const WidgetScreen({super.key});

  @override
  State<WidgetScreen> createState() => _WidgetScreenState();
}

class _WidgetScreenState extends State<WidgetScreen> {
  List<CustomBackgroundWidget> _widgets = [];
  bool _isLoading = false;

  // Editor-Status
  bool _isEditing = false;
  String? _editingId;
  final TextEditingController _nameController = TextEditingController();
  int _selectedColor = 0xFFFFFFFF;
  String _selectedPattern = 'none';
  double _selectedOpacity = 0.2;

  final List<int> _availableColors = [
    0xFFFFFFFF, // Weiß
    0xFFFFF9C4, // Gelb
    0xFFFFCC80, // Orange
    0xFFFFAB91, // Pfirsich
    0xFFE8F5E9, // Hellgrün
    0xFFE1F5FE, // Hellblau
    0xFFF3E5F5, // Hellviolett
  ];

  final Map<String, String> _patternNames = {
    'none': 'Kein Muster',
    'lines': 'Linien (Schule)',
    'grid': 'Karos (Mathe)',
    'dots': 'Punkte',
    'music': 'Notenlinien',
    'cornell': 'Cornell-Methode',
  };

  @override
  void initState() {
    super.initState();
    _loadWidgets();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _loadWidgets() async {
    setState(() => _isLoading = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      final String? jsonStr = prefs.getString('custom_widget_backgrounds');
      if (jsonStr != null) {
        final List<dynamic> decoded = jsonDecode(jsonStr);
        if (!mounted) return;
        setState(() {
          _widgets = decoded.map((item) => CustomBackgroundWidget.fromJson(item)).toList();
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Fehler beim Laden der Widgets: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _saveWidgetsList() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonStr = jsonEncode(_widgets.map((w) => w.toJson()).toList());
    await prefs.setString('custom_widget_backgrounds', jsonStr);
  }

  void _startCreate() {
    setState(() {
      _isEditing = true;
      _editingId = null;
      _nameController.text = '';
      _selectedColor = 0xFFFFFFFF;
      _selectedPattern = 'none';
      _selectedOpacity = 0.2;
    });
  }

  void _startEdit(CustomBackgroundWidget widget) {
    setState(() {
      _isEditing = true;
      _editingId = widget.id;
      _nameController.text = widget.name;
      _selectedColor = widget.colorValue;
      _selectedPattern = widget.pattern;
      _selectedOpacity = widget.opacity;
    });
  }

  Future<void> _saveCurrentWidget() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bitte einen Namen für die Vorlage eingeben.')),
      );
      return;
    }

    setState(() => _isLoading = true);
    try {
      if (_editingId == null) {
        // Neu erstellen
        final newWidget = CustomBackgroundWidget(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          name: name,
          colorValue: _selectedColor,
          pattern: _selectedPattern,
          opacity: _selectedOpacity,
        );
        _widgets.add(newWidget);
      } else {
        // Bearbeiten
        final idx = _widgets.indexWhere((w) => w.id == _editingId);
        if (idx != -1) {
          _widgets[idx] = CustomBackgroundWidget(
            id: _editingId!,
            name: name,
            colorValue: _selectedColor,
            pattern: _selectedPattern,
            opacity: _selectedOpacity,
          );
        }
      }
      await _saveWidgetsList();
      if (!mounted) return;
      setState(() {
        _isEditing = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Hintergrund-Vorlage erfolgreich gespeichert!')),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Fehler beim Speichern: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _deleteWidget(CustomBackgroundWidget widget) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Vorlage löschen?'),
        content: Text('Möchtest du die Hintergrund-Vorlage "${widget.name}" wirklich löschen?'),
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
      setState(() => _isLoading = true);
      try {
        _widgets.removeWhere((w) => w.id == widget.id);
        await _saveWidgetsList();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Vorlage gelöscht.')),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Fehler beim Löschen: $e')),
          );
        }
      } finally {
        if (mounted) {
          setState(() => _isLoading = false);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? (_editingId == null ? 'Neues Widget' : 'Widget bearbeiten') : 'Hintergrund-Widgets'),
        elevation: 0,
        actions: [
          if (!_isEditing)
            IconButton(
              icon: const Icon(Icons.add),
              tooltip: 'Vorlage erstellen',
              onPressed: _startCreate,
            ),
        ],
      ),
      body: Stack(
        children: [
          _isEditing ? _buildEditorView(themeColor) : _buildListView(themeColor),
          if (_isLoading)
            Container(
              color: Colors.black.withOpacity(0.3),
              child: const Center(child: CircularProgressIndicator()),
            ),
        ],
      ),
    );
  }

  Widget _buildListView(Color themeColor) {
    if (_widgets.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.palette_outlined, size: 64, color: Colors.grey.withOpacity(0.5)),
            const SizedBox(height: 16),
            const Text(
              'Keine eigenen Hintergrund-Widgets vorhanden.',
              style: TextStyle(color: Colors.grey, fontSize: 15),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: themeColor, foregroundColor: Colors.white),
              onPressed: _startCreate,
              icon: const Icon(Icons.add),
              label: const Text('Erstes Widget erstellen', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _widgets.length,
      itemBuilder: (context, index) {
        final widget = _widgets[index];

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          elevation: 2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: Colors.grey.withOpacity(0.15)),
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            leading: Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: Color(widget.colorValue),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.grey.withOpacity(0.3)),
              ),
              child: CustomPaint(
                painter: BackgroundPatternPainter(
                  isLines: widget.pattern == 'lines',
                  isGrid: widget.pattern == 'grid',
                  isDots: widget.pattern == 'dots',
                  isMusic: widget.pattern == 'music',
                  isCornell: widget.pattern == 'cornell',
                  backgroundColor: Color(widget.colorValue),
                  customOpacity: widget.opacity,
                  isCard: true,
                ),
              ),
            ),
            title: Text(
              widget.name,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 4.0),
              child: Text(
                'Muster: ${_patternNames[widget.pattern]}\nDeckkraft: ${(widget.opacity * 100).toStringAsFixed(0)}%',
                style: const TextStyle(fontSize: 11, color: Colors.grey),
              ),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.edit, color: Colors.blue),
                  tooltip: 'Bearbeiten',
                  onPressed: () => _startEdit(widget),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                  tooltip: 'Löschen',
                  onPressed: () => _deleteWidget(widget),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildEditorView(Color themeColor) {
    final previewColor = Color(_selectedColor);
    final previewIsDark = previewColor.computeLuminance() < 0.5;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Live Vorschau
        const Text(
          'Live-Vorschau:',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
        ),
        const SizedBox(height: 8),
        Container(
          height: 140,
          decoration: BoxDecoration(
            color: previewColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.withOpacity(0.3)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 6,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: CustomPaint(
            painter: BackgroundPatternPainter(
              isLines: _selectedPattern == 'lines',
              isGrid: _selectedPattern == 'grid',
              isDots: _selectedPattern == 'dots',
              isMusic: _selectedPattern == 'music',
              isCornell: _selectedPattern == 'cornell',
              backgroundColor: previewColor,
              customOpacity: _selectedOpacity,
              isCard: false,
            ),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _nameController.text.trim().isEmpty ? 'Meine Notiz' : _nameController.text,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                      color: previewIsDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Dies ist eine Live-Vorschau der Hintergrund-Vorlage mit dem Muster "${_patternNames[_selectedPattern]}" und einer Deckkraft von ${(_selectedOpacity * 100).toStringAsFixed(0)}%.',
                    style: TextStyle(
                      fontSize: 12,
                      color: previewIsDark ? Colors.white70 : Colors.black54,
                    ),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 24),

        // Name Eingabefeld
        TextField(
          controller: _nameController,
          decoration: const InputDecoration(
            labelText: 'Name der Vorlage',
            hintText: 'z.B. Zartes Notenblatt',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.title),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 20),

        // Farbwahl
        const Text(
          'Hintergrundfarbe wählen:',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 50,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            itemCount: _availableColors.length,
            itemBuilder: (context, index) {
              final colorVal = _availableColors[index];
              final isSelected = _selectedColor == colorVal;
              final colorIsDark = Color(colorVal).computeLuminance() < 0.5;

              return GestureDetector(
                onTap: () {
                  setState(() {
                    _selectedColor = colorVal;
                  });
                },
                child: Container(
                  width: 44,
                  margin: const EdgeInsets.only(right: 12),
                  decoration: BoxDecoration(
                    color: Color(colorVal),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isSelected ? themeColor : Colors.grey.withOpacity(0.4),
                      width: isSelected ? 3 : 1,
                    ),
                  ),
                  child: isSelected
                      ? Icon(
                          Icons.check,
                          color: colorIsDark ? Colors.white : Colors.black,
                        )
                      : null,
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 24),

        // Musterauswahl
        const Text(
          'Hintergrund-Muster wählen:',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: Colors.grey.withOpacity(0.3)),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            children: _patternNames.entries.map((entry) {
              return RadioListTile<String>(
                title: Text(entry.value),
                value: entry.key,
                groupValue: _selectedPattern,
                activeColor: themeColor,
                onChanged: (val) {
                  if (val != null) {
                    setState(() {
                      _selectedPattern = val;
                    });
                  }
                },
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 24),

        // Deckkraft Schieberegler
        if (_selectedPattern != 'none') ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Muster-Deckkraft:',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
              Text('${(_selectedOpacity * 100).toStringAsFixed(0)}%'),
            ],
          ),
          Slider(
            value: _selectedOpacity,
            min: 0.05,
            max: 1.0,
            divisions: 19, // Schritte von 0.05
            activeColor: themeColor,
            label: '${(_selectedOpacity * 100).toStringAsFixed(0)}%',
            onChanged: (val) {
              setState(() {
                _selectedOpacity = val;
              });
            },
          ),
          const SizedBox(height: 24),
        ],

        // Speichern / Abbrechen Buttons
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                onPressed: () {
                  setState(() {
                    _isEditing = false;
                  });
                },
                child: const Text('Abbrechen'),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: themeColor,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                onPressed: _saveCurrentWidget,
                child: const Text('Speichern', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 40),
      ],
    );
  }
}
