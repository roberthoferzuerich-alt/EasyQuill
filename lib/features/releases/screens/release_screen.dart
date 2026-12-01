import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

class ReleaseChange {
  final String type; // 'feature', 'improvement', 'fix'
  final String text;

  const ReleaseChange({required this.type, required this.text});

  factory ReleaseChange.fromJson(Map<String, dynamic> json) {
    return ReleaseChange(
      type: (json['type'] as String? ?? 'feature').toLowerCase(),
      text: json['text'] as String? ?? '',
    );
  }
}

class ReleaseEntry {
  final String version;
  final String date;
  final String title;
  final String summary;
  final List<ReleaseChange> changes;

  const ReleaseEntry({
    required this.version,
    required this.date,
    required this.title,
    required this.summary,
    required this.changes,
  });

  factory ReleaseEntry.fromJson(Map<String, dynamic> json) {
    final rawChanges = json['changes'] as List<dynamic>? ?? const [];
    return ReleaseEntry(
      version: json['version'] as String? ?? '',
      date: json['date'] as String? ?? '',
      title: json['title'] as String? ?? '',
      summary: json['summary'] as String? ?? '',
      changes: rawChanges
          .whereType<Map<String, dynamic>>()
          .map(ReleaseChange.fromJson)
          .toList(),
    );
  }

  static List<ReleaseEntry> parseList(String jsonString) {
    final decoded = jsonDecode(jsonString) as List<dynamic>;
    return decoded
        .whereType<Map<String, dynamic>>()
        .map(ReleaseEntry.fromJson)
        .toList();
  }
}

class ReleaseScreen extends StatefulWidget {
  const ReleaseScreen({super.key});

  @override
  State<ReleaseScreen> createState() => _ReleaseScreenState();
}

class _ReleaseScreenState extends State<ReleaseScreen> {
  late final Future<List<ReleaseEntry>> _releasesFuture;

  @override
  void initState() {
    super.initState();
    _releasesFuture = _loadReleases();
  }

  Future<List<ReleaseEntry>> _loadReleases() async {
    final jsonStr = await rootBundle.loadString('assets/md/releases.json');
    return ReleaseEntry.parseList(jsonStr);
  }

  String _formatDate(String isoDate) {
    final parts = isoDate.split('-');
    if (parts.length == 3) {
      return '${parts[2]}.${parts[1]}.${parts[0]}';
    }
    return isoDate;
  }

  ({String label, IconData icon, Color color}) _changeStyle(
    BuildContext context,
    String type,
  ) {
    switch (type) {
      case 'improvement':
        return (
          label: 'Verbessert',
          icon: Icons.auto_awesome,
          color: Colors.blue,
        );
      case 'fix':
        return (
          label: 'Behoben',
          icon: Icons.build_circle_outlined,
          color: Colors.orange,
        );
      case 'feature':
      default:
        return (
          label: 'Neu',
          icon: Icons.add_circle_outline,
          color: Colors.green,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Releases & Neuerungen',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        elevation: 0,
      ),
      body: FutureBuilder<List<ReleaseEntry>>(
        future: _releasesFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Fehler beim Laden der Release-Infos: ${snapshot.error}',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }

          final releases = snapshot.data ?? const [];
          if (releases.isEmpty) {
            return const Center(
              child: Text('Keine Release-Informationen vorhanden.'),
            );
          }

          final latest = releases.first;

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: releases.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return _buildHeaderCard(context, latest, releases.length);
              }
              final release = releases[index - 1];
              final isLatest = index == 1;
              return _buildReleaseCard(context, release, isLatest, colorScheme);
            },
          );
        },
      ),
    );
  }

  Widget _buildHeaderCard(
    BuildContext context,
    ReleaseEntry latest,
    int totalCount,
  ) {
    final colorScheme = Theme.of(context).colorScheme;

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      color: colorScheme.primaryContainer,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: colorScheme.primary,
              foregroundColor: colorScheme.onPrimary,
              child: const Icon(Icons.new_releases_outlined, size: 26),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'EasyQuill v${latest.version}',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Aktuelle Version • Stand ${_formatDate(latest.date)} • $totalCount ${totalCount == 1 ? 'Release' : 'Releases'}',
                    style: TextStyle(
                      fontSize: 13,
                      color: colorScheme.onPrimaryContainer.withValues(
                        alpha: 0.8,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReleaseCard(
    BuildContext context,
    ReleaseEntry release,
    bool isLatest,
    ColorScheme colorScheme,
  ) {
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      elevation: isLatest ? 2 : 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isLatest
              ? colorScheme.primary.withValues(alpha: 0.5)
              : colorScheme.outlineVariant.withValues(alpha: 0.4),
          width: isLatest ? 1.5 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: isLatest
                        ? colorScheme.primary
                        : colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'v${release.version}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: isLatest
                          ? colorScheme.onPrimary
                          : colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                if (isLatest) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.green.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text(
                      'Aktuell',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Colors.green,
                      ),
                    ),
                  ),
                ],
                const Spacer(),
                Text(
                  _formatDate(release.date),
                  style: TextStyle(
                    fontSize: 12,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            if (release.title.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                release.title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
            if (release.summary.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                release.summary,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.4,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 10),
            ...release.changes.map((change) {
              final style = _changeStyle(context, change.type);
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Icon(style.icon, size: 18, color: style.color),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: RichText(
                        text: TextSpan(
                          style: DefaultTextStyle.of(
                            context,
                          ).style.copyWith(fontSize: 13.5, height: 1.35),
                          children: [
                            TextSpan(
                              text: '${style.label}: ',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: style.color,
                              ),
                            ),
                            TextSpan(text: change.text),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}
