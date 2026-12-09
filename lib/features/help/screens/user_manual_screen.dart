import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

class _ManualChapter {
  final String title;
  final String markdown;

  const _ManualChapter({required this.title, required this.markdown});
}

class UserManualScreen extends StatefulWidget {
  const UserManualScreen({super.key});

  @override
  State<UserManualScreen> createState() => _UserManualScreenState();
}

class _UserManualScreenState extends State<UserManualScreen> {
  late final Future<String> _manualFuture;
  final TextEditingController _searchController = TextEditingController();
  bool _isSearching = false;
  String _searchQuery = '';
  int _selectedChapterIndex = 0; // 0 = Alle Kapitel

  @override
  void initState() {
    super.initState();
    _manualFuture = rootBundle.loadString('assets/md/user_manual.md');
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<_ManualChapter> _parseChapters(String fullMarkdown) {
    final chapters = <_ManualChapter>[
      _ManualChapter(title: 'Alle Kapitel', markdown: fullMarkdown),
    ];

    final matches = RegExp(
      r'^##\s+(.+)$',
      multiLine: true,
    ).allMatches(fullMarkdown).toList();

    for (var i = 0; i < matches.length; i++) {
      final start = matches[i].start;
      final end = i + 1 < matches.length
          ? matches[i + 1].start
          : fullMarkdown.length;
      final heading = matches[i].group(1)!.trim();
      final section = fullMarkdown.substring(start, end).trim();
      chapters.add(_ManualChapter(title: heading, markdown: section));
    }

    return chapters;
  }

  String _filterMarkdownByQuery(
    List<_ManualChapter> chapters,
    String query,
  ) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) {
      return chapters[_selectedChapterIndex.clamp(0, chapters.length - 1)]
          .markdown;
    }

    final matchingSections = chapters
        .skip(1)
        .where((c) => c.markdown.toLowerCase().contains(q))
        .map((c) => c.markdown)
        .toList();

    if (matchingSections.isEmpty) {
      return 'Keine passenden Abschnitte für **„$query“** gefunden.';
    }
    return matchingSections.join('\n\n---\n\n');
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        title: _isSearching
            ? TextField(
                controller: _searchController,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Im Handbuch suchen...',
                  border: InputBorder.none,
                ),
                onChanged: (value) {
                  setState(() => _searchQuery = value);
                },
              )
            : const Text(
                'Benutzerhandbuch',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
        actions: [
          IconButton(
            tooltip: _isSearching ? 'Suche schließen' : 'Im Handbuch suchen',
            icon: Icon(_isSearching ? Icons.close : Icons.search),
            onPressed: () {
              setState(() {
                _isSearching = !_isSearching;
                if (!_isSearching) {
                  _searchController.clear();
                  _searchQuery = '';
                }
              });
            },
          ),
        ],
      ),
      body: FutureBuilder<String>(
        future: _manualFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Fehler beim Laden des Benutzerhandbuchs: ${snapshot.error}',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }

          final raw = snapshot.data ?? '';
          if (raw.isEmpty) {
            return const Center(child: Text('Benutzerhandbuch ist leer.'));
          }

          final chapters = _parseChapters(raw);
          final safeIndex = _selectedChapterIndex.clamp(0, chapters.length - 1);
          final displayMarkdown = _searchQuery.trim().isNotEmpty
              ? _filterMarkdownByQuery(chapters, _searchQuery)
              : chapters[safeIndex].markdown;

          return Column(
            children: [
              if (chapters.length > 1 && _searchQuery.trim().isEmpty)
                SizedBox(
                  height: 52,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    itemCount: chapters.length,
                    itemBuilder: (context, index) {
                      final selected = safeIndex == index;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(
                            chapters[index].title,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: selected
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                              color: selected
                                  ? colorScheme.onPrimary
                                  : colorScheme.onSurface,
                            ),
                          ),
                          selected: selected,
                          selectedColor: colorScheme.primary,
                          onSelected: (_) {
                            setState(() => _selectedChapterIndex = index);
                          },
                        ),
                      );
                    },
                  ),
                ),
              Expanded(
                child: Markdown(
                  data: displayMarkdown,
                  selectable: true,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context))
                      .copyWith(
                        p: const TextStyle(fontSize: 15, height: 1.55),
                        h1: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: colorScheme.primary,
                        ),
                        h2: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                          color: colorScheme.primary,
                        ),
                        h3: TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w600,
                          color: colorScheme.secondary,
                        ),
                        blockquoteDecoration: BoxDecoration(
                          color: colorScheme.primaryContainer.withValues(
                            alpha: 0.35,
                          ),
                          borderRadius: BorderRadius.circular(8),
                          border: Border(
                            left: BorderSide(
                              color: colorScheme.primary,
                              width: 4,
                            ),
                          ),
                        ),
                        code: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 13,
                          color: isDark
                              ? Colors.amber.shade200
                              : Colors.deepOrange.shade800,
                          backgroundColor: colorScheme.surfaceContainerHighest
                              .withValues(alpha: 0.6),
                        ),
                        tableBorder: TableBorder.all(
                          color: colorScheme.outlineVariant,
                          width: 1,
                        ),
                        tableCellsPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                      ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
