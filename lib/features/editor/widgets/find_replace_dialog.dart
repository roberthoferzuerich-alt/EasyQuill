import 'package:flutter/material.dart';

/// Rückgabepaket einer einzelnen oder globalen Ersetzung für Undo/Redo.
class _ReplaceAction {
  /// Liste der durchgeführten Ersetzungen in Ausführungsreihenfolge.
  final List<({int start, String oldText, String newText})> edits;
  final String description;

  const _ReplaceAction({
    required this.edits,
    required this.description,
  });
}

/// Wiederverwendbarer „Suchen & Ersetzen“-Dialog mit Live-Treffervorschau,
/// Einzeln/Alle ersetzen sowie vollständigem Undo- & Redo-Verlauf.
class FindReplaceDialog extends StatefulWidget {
  final String initialQuery;
  final String Function() getText;
  final void Function(int start, int length, String replacement) applyEdit;
  final void Function(int start, int end)? onSelectMatch;

  const FindReplaceDialog({
    super.key,
    this.initialQuery = '',
    required this.getText,
    required this.applyEdit,
    this.onSelectMatch,
  });

  @override
  State<FindReplaceDialog> createState() => _FindReplaceDialogState();
}

class _FindReplaceDialogState extends State<FindReplaceDialog> {
  late final TextEditingController _searchController;
  final TextEditingController _replaceController = TextEditingController();

  bool _caseSensitive = false;
  List<({int start, int end})> _matches = const [];
  int _activeIndex = -1;
  String? _statusMessage;

  final List<_ReplaceAction> _undoStack = [];
  final List<_ReplaceAction> _redoStack = [];

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: widget.initialQuery);
    if (widget.initialQuery.isNotEmpty) {
      _recomputeMatches(selectCurrent: false);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _replaceController.dispose();
    super.dispose();
  }

  void _recomputeMatches({bool selectCurrent = true, int? preferredIndex}) {
    final query = _searchController.text;
    if (query.isEmpty) {
      setState(() {
        _matches = const [];
        _activeIndex = -1;
      });
      return;
    }

    final text = widget.getText();
    final pattern = RegExp(
      RegExp.escape(query),
      caseSensitive: _caseSensitive,
    );
    final found = pattern
        .allMatches(text)
        .map((m) => (start: m.start, end: m.end))
        .toList();

    int nextIndex;
    if (found.isEmpty) {
      nextIndex = -1;
    } else if (preferredIndex != null) {
      nextIndex = preferredIndex.clamp(0, found.length - 1);
    } else if (_activeIndex >= 0 && _activeIndex < found.length) {
      nextIndex = _activeIndex;
    } else {
      nextIndex = 0;
    }

    setState(() {
      _matches = found;
      _activeIndex = nextIndex;
    });

    if (selectCurrent && nextIndex >= 0) {
      final m = found[nextIndex];
      widget.onSelectMatch?.call(m.start, m.end);
    }
  }

  void _jumpMatch(int delta) {
    if (_matches.isEmpty) return;
    final raw = (_activeIndex + delta) % _matches.length;
    final next = raw < 0 ? raw + _matches.length : raw;
    setState(() => _activeIndex = next);
    final m = _matches[next];
    widget.onSelectMatch?.call(m.start, m.end);
  }

  void _replaceCurrent() {
    if (_matches.isEmpty || _activeIndex < 0 || _activeIndex >= _matches.length) {
      return;
    }
    final text = widget.getText();
    final match = _matches[_activeIndex];
    final oldText = text.substring(match.start, match.end);
    final newText = _replaceController.text;

    widget.applyEdit(match.start, match.end - match.start, newText);

    _undoStack.add(
      _ReplaceAction(
        edits: [(start: match.start, oldText: oldText, newText: newText)],
        description: '1 Stelle ersetzt',
      ),
    );
    _redoStack.clear();

    final prevIdx = _activeIndex;
    _statusMessage = '1 Stelle ersetzt';
    _recomputeMatches(preferredIndex: prevIdx);
  }

  void _replaceAll() {
    if (_matches.isEmpty) return;
    final text = widget.getText();
    final newText = _replaceController.text;
    final edits = <({int start, String oldText, String newText})>[];

    // Von hinten nach vorne ersetzen, damit alle Indizes exakt bleiben
    for (var i = _matches.length - 1; i >= 0; i--) {
      final m = _matches[i];
      final oldText = text.substring(m.start, m.end);
      widget.applyEdit(m.start, m.end - m.start, newText);
      edits.add((start: m.start, oldText: oldText, newText: newText));
    }

    final count = edits.length;
    _undoStack.add(
      _ReplaceAction(
        edits: edits,
        description: '$count ${count == 1 ? 'Stelle' : 'Stellen'} ersetzt',
      ),
    );
    _redoStack.clear();

    _statusMessage = '$count ${count == 1 ? 'Stelle' : 'Stellen'} ersetzt';
    _recomputeMatches(selectCurrent: false);
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    final action = _undoStack.removeLast();
    // Rückwärts in umgekehrter Ausführungsreihenfolge zurückrollen
    for (var i = action.edits.length - 1; i >= 0; i--) {
      final edit = action.edits[i];
      widget.applyEdit(edit.start, edit.newText.length, edit.oldText);
    }
    _redoStack.add(action);
    _statusMessage = 'Rückgängig: ${action.description}';
    _recomputeMatches(selectCurrent: false);
  }

  void _redo() {
    if (_redoStack.isEmpty) return;
    final action = _redoStack.removeLast();
    for (final edit in action.edits) {
      widget.applyEdit(edit.start, edit.oldText.length, edit.newText);
    }
    _undoStack.add(action);
    _statusMessage = 'Wiederholt: ${action.description}';
    _recomputeMatches(selectCurrent: false);
  }

  Widget _buildMatchPreview(ColorScheme colorScheme) {
    if (_matches.isEmpty || _activeIndex < 0 || _activeIndex >= _matches.length) {
      return const SizedBox.shrink();
    }
    final text = widget.getText();
    final match = _matches[_activeIndex];
    final contextStart = (match.start - 28).clamp(0, text.length);
    final contextEnd = (match.end + 28).clamp(0, text.length);

    final prefix = (contextStart > 0 ? '…' : '') +
        text.substring(contextStart, match.start).replaceAll('\n', ' ');
    final hit = text.substring(match.start, match.end).replaceAll('\n', ' ');
    final suffix = text.substring(match.end, contextEnd).replaceAll('\n', ' ') +
        (contextEnd < text.length ? '…' : '');

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(8),
      ),
      child: RichText(
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        text: TextSpan(
          style: TextStyle(
            fontSize: 12.5,
            color: colorScheme.onSurfaceVariant,
          ),
          children: [
            TextSpan(text: prefix),
            TextSpan(
              text: hit,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: colorScheme.onPrimaryContainer,
                backgroundColor: Colors.amber.withValues(alpha: 0.55),
              ),
            ),
            TextSpan(text: suffix),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final hasQuery = _searchController.text.isNotEmpty;
    final hasMatches = _matches.isNotEmpty;

    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.find_replace, color: colorScheme.primary),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'Suchen & Ersetzen',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
          IconButton(
            key: const Key('find_replace_undo_button'),
            tooltip: 'Rückgängig (${_undoStack.length})',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.undo),
            onPressed: _undoStack.isEmpty ? null : _undo,
          ),
          IconButton(
            key: const Key('find_replace_redo_button'),
            tooltip: 'Wiederholen (${_redoStack.length})',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.redo),
            onPressed: _redoStack.isEmpty ? null : _redo,
          ),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const Key('find_replace_search_field'),
                controller: _searchController,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Suchen nach',
                  prefixIcon: const Icon(Icons.search, size: 20),
                  border: const OutlineInputBorder(),
                  isDense: true,
                  suffixText: hasQuery
                      ? (hasMatches
                          ? '${_activeIndex + 1} / ${_matches.length}'
                          : '0 Treffer')
                      : null,
                ),
                onChanged: (_) {
                  _statusMessage = null;
                  _recomputeMatches();
                },
                onSubmitted: (_) => _jumpMatch(1),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('find_replace_replace_field'),
                controller: _replaceController,
                decoration: const InputDecoration(
                  labelText: 'Ersetzen durch',
                  prefixIcon: Icon(Icons.edit_outlined, size: 20),
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                onSubmitted: (_) => _replaceCurrent(),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () {
                        setState(() => _caseSensitive = !_caseSensitive);
                        _recomputeMatches();
                      },
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Checkbox(
                            key: const Key('find_replace_case_sensitive'),
                            value: _caseSensitive,
                            visualDensity: VisualDensity.compact,
                            onChanged: (val) {
                              setState(() => _caseSensitive = val ?? false);
                              _recomputeMatches();
                            },
                          ),
                          const Flexible(
                            child: Text(
                              'Groß-/Kleinschreibung',
                              style: TextStyle(fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    key: const Key('find_replace_prev_button'),
                    tooltip: 'Vorheriger Treffer',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.keyboard_arrow_up),
                    onPressed: hasMatches ? () => _jumpMatch(-1) : null,
                  ),
                  IconButton(
                    key: const Key('find_replace_next_button'),
                    tooltip: 'Nächster Treffer',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.keyboard_arrow_down),
                    onPressed: hasMatches ? () => _jumpMatch(1) : null,
                  ),
                ],
              ),
              if (hasMatches) ...[
                const SizedBox(height: 6),
                _buildMatchPreview(colorScheme),
              ],
              if (_statusMessage != null) ...[
                const SizedBox(height: 8),
                Text(
                  _statusMessage!,
                  key: const Key('find_replace_status_text'),
                  style: TextStyle(
                    fontSize: 12.5,
                    color: colorScheme.primary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Schließen'),
        ),
        OutlinedButton(
          key: const Key('find_replace_single_button'),
          onPressed: hasMatches ? _replaceCurrent : null,
          child: const Text('Ersetzen'),
        ),
        FilledButton(
          key: const Key('find_replace_all_button'),
          onPressed: hasMatches ? _replaceAll : null,
          child: const Text('Alle ersetzen'),
        ),
      ],
    );
  }
}
