import 'package:flutter/material.dart';
import '../services/markdown_lint_engine.dart';

class MarkdownLintPanel extends StatefulWidget {
  final List<MarkdownIssue> issues;
  final MarkdownIssue? selectedIssue;
  final ValueChanged<MarkdownIssue> onSelectIssue;
  final ValueChanged<MarkdownIssue> onAcceptFix;
  final VoidCallback onAcceptAllFixes;
  final VoidCallback onClose;

  const MarkdownLintPanel({
    super.key,
    required this.issues,
    required this.selectedIssue,
    required this.onSelectIssue,
    required this.onAcceptFix,
    required this.onAcceptAllFixes,
    required this.onClose,
  });

  static Color severityColor(MarkdownIssueSeverity severity) {
    switch (severity) {
      case MarkdownIssueSeverity.error:
        return Colors.red.shade600;
      case MarkdownIssueSeverity.warning:
        return Colors.orange.shade700;
      case MarkdownIssueSeverity.info:
        return Colors.blue.shade600;
    }
  }

  static IconData severityIcon(MarkdownIssueSeverity severity) {
    switch (severity) {
      case MarkdownIssueSeverity.error:
        return Icons.error_outline;
      case MarkdownIssueSeverity.warning:
        return Icons.warning_amber_rounded;
      case MarkdownIssueSeverity.info:
        return Icons.info_outline;
    }
  }

  static String severityLabel(MarkdownIssueSeverity severity) {
    switch (severity) {
      case MarkdownIssueSeverity.error:
        return 'Fehler';
      case MarkdownIssueSeverity.warning:
        return 'Warnung';
      case MarkdownIssueSeverity.info:
        return 'Hinweis';
    }
  }

  @override
  State<MarkdownLintPanel> createState() => _MarkdownLintPanelState();
}

class _MarkdownLintPanelState extends State<MarkdownLintPanel> {
  final Set<String> _expandedKeys = {};

  String _issueKey(MarkdownIssue issue) =>
      '${issue.ruleId}_${issue.lineNumber}_${issue.startOffset}';

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final errorsCount = widget.issues
        .where((i) => i.severity == MarkdownIssueSeverity.error)
        .length;
    final warningsCount = widget.issues
        .where((i) => i.severity == MarkdownIssueSeverity.warning)
        .length;
    final infosCount = widget.issues
        .where((i) => i.severity == MarkdownIssueSeverity.info)
        .length;
    final fixableCount = widget.issues.where((i) => i.canAutoFix).length;

    return Material(
      color: colorScheme.surfaceContainerLow,
      elevation: 4,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Divider(height: 1, color: colorScheme.outlineVariant),
          // Header-Leiste
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                Icon(
                  widget.issues.isEmpty
                      ? Icons.check_circle_outline
                      : Icons.fact_check_outlined,
                  size: 20,
                  color: widget.issues.isEmpty
                      ? Colors.green
                      : colorScheme.primary,
                ),
                const SizedBox(width: 8),
                const Text(
                  'Markdown-Prüfung',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(width: 8),
                if (errorsCount > 0)
                  _buildCountPill('$errorsCount Fehler', Colors.red.shade600),
                if (warningsCount > 0)
                  _buildCountPill(
                    '$warningsCount Warn.',
                    Colors.orange.shade700,
                  ),
                if (infosCount > 0)
                  _buildCountPill('$infosCount Hinw.', Colors.blue.shade600),
                const Spacer(),
                if (fixableCount > 0)
                  TextButton.icon(
                    onPressed: widget.onAcceptAllFixes,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      foregroundColor: colorScheme.primary,
                    ),
                    icon: const Icon(Icons.auto_fix_high, size: 16),
                    label: Text('Alle korrigieren ($fixableCount)'),
                  ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Prüfung schließen',
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: widget.onClose,
                ),
              ],
            ),
          ),
          Divider(height: 1, color: colorScheme.outlineVariant),
          // Inhalt
          if (widget.issues.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20, horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.verified_outlined, color: Colors.green, size: 22),
                  SizedBox(width: 8),
                  Text(
                    'Keine Markdown-Fehler gefunden – alles sauber formatiert!',
                    style: TextStyle(fontSize: 13.5),
                  ),
                ],
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 250),
              child: ListView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.all(8),
                itemCount: widget.issues.length,
                itemBuilder: (context, index) {
                  final issue = widget.issues[index];
                  final key = _issueKey(issue);
                  final isExpanded = _expandedKeys.contains(key);
                  final isSelected =
                      widget.selectedIssue != null &&
                      _issueKey(widget.selectedIssue!) == key;
                  final sevColor = MarkdownLintPanel.severityColor(
                    issue.severity,
                  );

                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    elevation: isSelected ? 2 : 0,
                    color: isSelected
                        ? sevColor.withValues(alpha: 0.08)
                        : colorScheme.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: BorderSide(
                        color: isSelected
                            ? sevColor
                            : sevColor.withValues(alpha: 0.35),
                        width: isSelected ? 1.5 : 1,
                      ),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => widget.onSelectIssue(issue),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  MarkdownLintPanel.severityIcon(
                                    issue.severity,
                                  ),
                                  color: sevColor,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          Text(
                                            issue.title,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 13.5,
                                            ),
                                          ),
                                          _buildMetaTag(
                                            'Zeile ${issue.lineNumber}',
                                            sevColor,
                                          ),
                                          _buildMetaTag(
                                            issue.ruleId,
                                            colorScheme.onSurfaceVariant,
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        issue.message,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                if (issue.canAutoFix)
                                  FilledButton.tonalIcon(
                                    onPressed: () => widget.onAcceptFix(issue),
                                    style: FilledButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                    ),
                                    icon: const Icon(Icons.check, size: 16),
                                    label: const Text(
                                      'Korrigieren',
                                      style: TextStyle(fontSize: 12),
                                    ),
                                  ),
                                OutlinedButton.icon(
                                  onPressed: () {
                                    setState(() {
                                      if (isExpanded) {
                                        _expandedKeys.remove(key);
                                      } else {
                                        _expandedKeys.add(key);
                                      }
                                    });
                                  },
                                  style: OutlinedButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                  ),
                                  icon: Icon(
                                    isExpanded
                                        ? Icons.expand_less
                                        : Icons.help_outline,
                                    size: 16,
                                  ),
                                  label: Text(
                                    isExpanded
                                        ? 'Erklärung ausblenden'
                                        : 'Erklärung',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                              ],
                            ),
                            if (isExpanded) ...[
                              const SizedBox(height: 10),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: colorScheme.surfaceContainerHighest
                                      .withValues(alpha: 0.55),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      issue.explanation,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        height: 1.4,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    _buildExampleBox(
                                      label: 'Vorher (fehlerhaft)',
                                      code: issue.exampleBefore,
                                      color: Colors.red.shade600,
                                    ),
                                    const SizedBox(height: 6),
                                    _buildExampleBox(
                                      label: 'Nachher (korrekt)',
                                      code: issue.exampleAfter,
                                      color: Colors.green.shade700,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCountPill(String text, Color color) {
    return Container(
      margin: const EdgeInsets.only(right: 6),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }

  Widget _buildMetaTag(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }

  Widget _buildExampleBox({
    required String label,
    required String code,
    required Color color,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            code,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          ),
        ],
      ),
    );
  }
}
