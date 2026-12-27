import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import '../../../data/services/markdown_image_store.dart';

enum ImageFloatAlign { left, right, center }

/// Beschreibt ein im Markdown verankertes Bild mit optionalem Textumfluss & Bildunterschrift:
/// `![Das weiße Einhorn|float=left,width=220](eqimg://bild_...)`
class FloatingImageSpec {
  final String alt;
  final String source;
  final ImageFloatAlign align;
  final double width;

  const FloatingImageSpec({
    required this.alt,
    required this.source,
    required this.align,
    required this.width,
  });

  static final RegExp floatMarkdownRegex = RegExp(
    r'!\[([^\|\]]*)\|([^\]]*)\]\(([^)]+)\)',
  );

  bool get hasCaption =>
      alt.trim().isNotEmpty && alt.trim().toLowerCase() != 'bild';

  String get alignToken => switch (align) {
    ImageFloatAlign.left => 'left',
    ImageFloatAlign.right => 'right',
    ImageFloatAlign.center => 'center',
  };

  String toMarkdown() {
    final cleanAlt = alt.trim().isEmpty
        ? 'Bild'
        : alt.trim().replaceAll('|', ' ').replaceAll(']', '');
    return '![$cleanAlt|float=$alignToken,width=${width.round()}]($source)';
  }

  /// Erzeugt eine sauber formatierte 2-Spalten-Bildergalerie mit optionalen Bildunterschriften.
  static String buildTwoColumnGallery({
    required String source1,
    required String caption1,
    required String source2,
    required String caption2,
  }) {
    final c1 = caption1.trim();
    final c2 = caption2.trim();
    final hasAnyCaption = c1.isNotEmpty || c2.isNotEmpty;
    final sb = StringBuffer()
      ..writeln('| Bild 1 | Bild 2 |')
      ..writeln('| :---: | :---: |')
      ..writeln('| ![Bild]($source1) | ![Bild]($source2) |');
    if (hasAnyCaption) {
      sb.writeln(
        '| ${c1.isNotEmpty ? '*$c1*' : ''} | ${c2.isNotEmpty ? '*$c2*' : ''} |',
      );
    }
    return sb.toString().trimRight();
  }

  static FloatingImageSpec? tryParseLine(String line) {
    final match = floatMarkdownRegex.firstMatch(line.trim());
    if (match == null || match.start != 0 || match.end != line.trim().length) {
      return null;
    }
    return fromMatch(match);
  }

  static FloatingImageSpec fromMatch(Match match) {
    final alt = (match.group(1) ?? 'Bild').trim();
    final meta = match.group(2) ?? '';
    final source = (match.group(3) ?? '').trim();

    var align = ImageFloatAlign.left;
    double width = 200;

    for (final part in meta.split(',')) {
      final kv = part.split('=');
      if (kv.length != 2) continue;
      final key = kv[0].trim().toLowerCase();
      final val = kv[1].trim().toLowerCase();
      if (key == 'float') {
        if (val == 'right') {
          align = ImageFloatAlign.right;
        } else if (val == 'center') {
          align = ImageFloatAlign.center;
        } else {
          align = ImageFloatAlign.left;
        }
      } else if (key == 'width') {
        final parsed = double.tryParse(val.replaceAll('px', ''));
        if (parsed != null) {
          width = parsed.clamp(80.0, 500.0);
        }
      }
    }

    return FloatingImageSpec(
      alt: alt.isEmpty ? 'Bild' : alt,
      source: source,
      align: align,
      width: width,
    );
  }

  /// Wandelt alle `![Alt|float=...,width=...](src)` im Markdown in HTML-`<img>`/`<figure>`
  /// mit echtem CSS-`float` um (für den HTML-Export).
  static String replaceWithHtmlFloats(String markdown) {
    return markdown.replaceAllMapped(floatMarkdownRegex, (m) {
      final spec = fromMatch(m);
      final w = spec.width.round();
      final boxStyle = switch (spec.align) {
        ImageFloatAlign.left =>
          'float: left; width: ${w}px; max-width: 55%; margin: 4px 16px 12px 0;',
        ImageFloatAlign.right =>
          'float: right; width: ${w}px; max-width: 55%; margin: 4px 0 12px 16px;',
        ImageFloatAlign.center =>
          'display: block; width: ${w}px; max-width: 100%; margin: 12px auto;',
      };
      if (spec.hasCaption) {
        return '<figure style="$boxStyle text-align: center;">'
            '<img src="${spec.source}" alt="${spec.alt}" style="width: 100%; border-radius: 8px; display: block;" />'
            '<figcaption style="font-style: italic; font-size: 0.9em; margin-top: 4px; color: #555;">${spec.alt}</figcaption>'
            '</figure>';
      }
      return '<img src="${spec.source}" alt="${spec.alt}" style="$boxStyle border-radius: 8px;" />';
    });
  }
}

/// Frei beweglicher, skalierbarer Bildrahmen über dem Dokument mit exakter
/// Absatz-Auswahl, Bildunterschrift und optionaler 2-Bilder-Galerie.
class FloatingImageOverlay extends StatefulWidget {
  final String imageSource;
  final List<String> paragraphs;
  final int initialParagraphIndex;
  final Future<String?> Function()? onPickSecondImage;
  final VoidCallback onCancel;
  final void Function({
    required ImageFloatAlign align,
    required double width,
    required int paragraphIndex,
    required String caption,
    String? secondImageSource,
    String? secondCaption,
  }) onFix;

  const FloatingImageOverlay({
    super.key,
    required this.imageSource,
    this.paragraphs = const [],
    this.initialParagraphIndex = 0,
    this.onPickSecondImage,
    required this.onCancel,
    required this.onFix,
  });

  @override
  State<FloatingImageOverlay> createState() => _FloatingImageOverlayState();
}

class _FloatingImageOverlayState extends State<FloatingImageOverlay> {
  Offset _position = const Offset(24, 140);
  double _frameWidth = 200;
  ImageFloatAlign _align = ImageFloatAlign.left;
  late int _selectedParagraphIndex;
  final TextEditingController _captionController = TextEditingController();
  final TextEditingController _secondCaptionController =
      TextEditingController();
  String? _secondImageSource;

  @override
  void initState() {
    super.initState();
    final maxIdx = widget.paragraphs.length; // maxIdx == "Am Ende"
    _selectedParagraphIndex = widget.initialParagraphIndex.clamp(0, maxIdx);
  }

  @override
  void dispose() {
    _captionController.dispose();
    _secondCaptionController.dispose();
    super.dispose();
  }

  Widget _buildImagePreview(String source) {
    if (source.startsWith(MarkdownImageStore.schemePrefix) ||
        source.startsWith('data:image/')) {
      final bytes = MarkdownImageStore.resolveBytesSync(source);
      if (bytes != null) {
        return Image.memory(bytes, fit: BoxFit.cover);
      }
    } else if (source.startsWith('http://') ||
        source.startsWith('https://') ||
        source.startsWith('blob:')) {
      return Image.network(source, fit: BoxFit.cover);
    } else if (!kIsWeb) {
      return Image.file(File(source), fit: BoxFit.cover);
    }
    return const Center(
      child: Icon(Icons.image_outlined, size: 42, color: Colors.grey),
    );
  }

  String _paragraphPreviewLabel(int idx) {
    if (idx >= widget.paragraphs.length) {
      return 'Am Ende des Dokuments';
    }
    final cleaned = widget.paragraphs[idx]
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final shortText = cleaned.length > 36
        ? '${cleaned.substring(0, 36)}…'
        : cleaned;
    return 'Absatz ${idx + 1}: ${shortText.isEmpty ? '(leer)' : shortText}';
  }

  Future<void> _addSecondImage() async {
    final picker = widget.onPickSecondImage;
    if (picker == null) return;
    final second = await picker();
    if (second != null && mounted) {
      setState(() {
        _secondImageSource = second;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final totalOptions = widget.paragraphs.length + 1;
    final isTwoColumn = _secondImageSource != null;

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth;
        final maxH = constraints.maxHeight;
        final clampedWidth = _frameWidth
            .clamp(120.0, math.min(340.0, maxW - 32))
            .toDouble();
        final frameHeight = clampedWidth * 0.72;
        final minTop = math.min(148.0, maxH * 0.35);
        final dx = _position.dx
            .clamp(8.0, math.max(8.0, maxW - clampedWidth - 8))
            .toDouble();
        final dy = _position.dy
            .clamp(minTop, math.max(minTop, maxH - frameHeight - 16))
            .toDouble();

        return Stack(
          children: [
            // Dezente Abdunklung als Hinweis, dass der Rahmen positioniert wird
            Positioned.fill(
              child: IgnorePointer(
                child: Container(color: Colors.black.withValues(alpha: 0.14)),
              ),
            ),

            // Obere Steuerleiste: Ziel-Absatz, Ausrichtung, Bildunterschrift & Fixieren
            Positioned(
              top: 8,
              left: 12,
              right: 12,
              child: Material(
                elevation: 5,
                borderRadius: BorderRadius.circular(14),
                color: colorScheme.surface,
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Zeile 1: Ziel-Absatz exakt wählen
                      Row(
                        children: [
                          Icon(
                            Icons.place_outlined,
                            size: 18,
                            color: colorScheme.primary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<int>(
                                key: const Key('floating_frame_paragraph_dropdown'),
                                isExpanded: true,
                                isDense: true,
                                value: _selectedParagraphIndex.clamp(
                                  0,
                                  totalOptions - 1,
                                ),
                                items: List.generate(totalOptions, (idx) {
                                  return DropdownMenuItem<int>(
                                    value: idx,
                                    child: Text(
                                      _paragraphPreviewLabel(idx),
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 12.5),
                                    ),
                                  );
                                }),
                                onChanged: (val) {
                                  if (val != null) {
                                    setState(
                                      () => _selectedParagraphIndex = val,
                                    );
                                  }
                                },
                              ),
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: 'Einen Absatz nach oben',
                            icon: const Icon(Icons.keyboard_arrow_up, size: 20),
                            onPressed: _selectedParagraphIndex > 0
                                ? () => setState(
                                    () => _selectedParagraphIndex--,
                                  )
                                : null,
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: 'Einen Absatz nach unten',
                            icon: const Icon(
                              Icons.keyboard_arrow_down,
                              size: 20,
                            ),
                            onPressed:
                                _selectedParagraphIndex < totalOptions - 1
                                ? () => setState(
                                    () => _selectedParagraphIndex++,
                                  )
                                : null,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      // Zeile 2: Ausrichtung + 2 Bilder nebeneinander + Aktionen
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        alignment: WrapAlignment.spaceBetween,
                        children: [
                          Wrap(
                            spacing: 4,
                            children: [
                              ChoiceChip(
                                label: const Text(
                                  'Links',
                                  style: TextStyle(fontSize: 11.5),
                                ),
                                visualDensity: VisualDensity.compact,
                                selected:
                                    !isTwoColumn &&
                                    _align == ImageFloatAlign.left,
                                onSelected: (_) => setState(() {
                                  _secondImageSource = null;
                                  _align = ImageFloatAlign.left;
                                  _position = Offset(16, dy);
                                }),
                              ),
                              ChoiceChip(
                                label: const Text(
                                  'Zentriert',
                                  style: TextStyle(fontSize: 11.5),
                                ),
                                visualDensity: VisualDensity.compact,
                                selected:
                                    !isTwoColumn &&
                                    _align == ImageFloatAlign.center,
                                onSelected: (_) => setState(() {
                                  _secondImageSource = null;
                                  _align = ImageFloatAlign.center;
                                  _position = Offset(
                                    (maxW - clampedWidth) / 2,
                                    dy,
                                  );
                                }),
                              ),
                              ChoiceChip(
                                label: const Text(
                                  'Rechts',
                                  style: TextStyle(fontSize: 11.5),
                                ),
                                visualDensity: VisualDensity.compact,
                                selected:
                                    !isTwoColumn &&
                                    _align == ImageFloatAlign.right,
                                onSelected: (_) => setState(() {
                                  _secondImageSource = null;
                                  _align = ImageFloatAlign.right;
                                  _position = Offset(
                                    maxW - clampedWidth - 16,
                                    dy,
                                  );
                                }),
                              ),
                              if (widget.onPickSecondImage != null)
                                ActionChip(
                                  avatar: Icon(
                                    Icons.view_column_outlined,
                                    size: 16,
                                    color: isTwoColumn
                                        ? colorScheme.primary
                                        : null,
                                  ),
                                  label: Text(
                                    isTwoColumn
                                        ? '2. Bild ändern'
                                        : '+ 2. Bild daneben',
                                    style: const TextStyle(fontSize: 11.5),
                                  ),
                                  visualDensity: VisualDensity.compact,
                                  onPressed: _addSecondImage,
                                ),
                            ],
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              TextButton(
                                onPressed: widget.onCancel,
                                child: const Text('Abbrechen'),
                              ),
                              const SizedBox(width: 4),
                              FilledButton.icon(
                                key: const Key('floating_frame_fix_button'),
                                onPressed: () {
                                  widget.onFix(
                                    align: _align,
                                    width: clampedWidth,
                                    paragraphIndex: _selectedParagraphIndex,
                                    caption: _captionController.text.trim(),
                                    secondImageSource: _secondImageSource,
                                    secondCaption: _secondCaptionController.text
                                        .trim(),
                                  );
                                },
                                icon: const Icon(Icons.push_pin, size: 16),
                                label: const Text('Fixieren'),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      // Zeile 3: Optionale Bildunterschrift(en)
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              key: const Key('floating_frame_caption_field'),
                              controller: _captionController,
                              style: const TextStyle(fontSize: 12.5),
                              decoration: InputDecoration(
                                hintText: isTwoColumn
                                    ? 'Bildunterschrift Bild 1 (optional)'
                                    : 'Bildunterschrift (optional, z. B. Einhorn im Wald)',
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 7,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                            ),
                          ),
                          if (isTwoColumn) ...[
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _secondCaptionController,
                                style: const TextStyle(fontSize: 12.5),
                                decoration: InputDecoration(
                                  hintText: 'Bildunterschrift Bild 2 (optional)',
                                  isDense: true,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 7,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Der frei bewegliche & skalierbare Bildrahmen
            Positioned(
              left: dx,
              top: dy,
              width: isTwoColumn ? math.min(maxW - 32, clampedWidth * 1.6) : clampedWidth,
              height: frameHeight,
              child: GestureDetector(
                key: const Key('floating_frame_draggable'),
                onPanUpdate: (details) {
                  setState(() {
                    final activeW = isTwoColumn
                        ? math.min(maxW - 32, clampedWidth * 1.6)
                        : clampedWidth;
                    final nextX = (dx + details.delta.dx)
                        .clamp(8.0, math.max(8.0, maxW - activeW - 8))
                        .toDouble();
                    final nextY = (dy + details.delta.dy)
                        .clamp(minTop, math.max(minTop, maxH - frameHeight - 16))
                        .toDouble();
                    _position = Offset(nextX, nextY);
                  });
                },
                child: Material(
                  elevation: 8,
                  borderRadius: BorderRadius.circular(12),
                  clipBehavior: Clip.antiAlias,
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: colorScheme.primary,
                        width: 2.5,
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (isTwoColumn)
                          Row(
                            children: [
                              Expanded(
                                child: _buildImagePreview(widget.imageSource),
                              ),
                              const VerticalDivider(width: 2, thickness: 2),
                              Expanded(
                                child: _buildImagePreview(_secondImageSource!),
                              ),
                            ],
                          )
                        else
                          _buildImagePreview(widget.imageSource),
                        // Info-Pill oben links
                        Positioned(
                          top: 6,
                          left: 6,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              isTwoColumn
                                  ? '2 Bilder nebeneinander'
                                  : 'Ziehen • ${clampedWidth.round()} px',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        // Skalier-Griff unten rechts
                        if (!isTwoColumn)
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onPanUpdate: (details) {
                                setState(() {
                                  _frameWidth = (_frameWidth + details.delta.dx)
                                      .clamp(120.0, math.min(340.0, maxW - 32));
                                });
                              },
                              child: Container(
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  color: colorScheme.primary,
                                  borderRadius: const BorderRadius.only(
                                    topLeft: Radius.circular(10),
                                  ),
                                ),
                                child: Icon(
                                  Icons.open_in_full,
                                  size: 16,
                                  color: colorScheme.onPrimary,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Rendert Markdown inkl. echtem Magazin-Textumfluss um fixierte Bildrahmen
/// (`![Bildunterschrift|float=left,width=220](...)` und `float=right`).
class WrappingMarkdownPreview extends StatelessWidget {
  final String data;
  final MarkdownStyleSheet styleSheet;
  final MarkdownImageBuilder imageBuilder;
  final Color textColor;
  final double fontSize;

  const WrappingMarkdownPreview({
    super.key,
    required this.data,
    required this.styleSheet,
    required this.imageBuilder,
    required this.textColor,
    required this.fontSize,
  });

  Widget _buildCaptionedImage(FloatingImageSpec spec) {
    final img = imageBuilder(Uri.parse(spec.source), null, spec.alt);
    if (!spec.hasCaption) return img;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        img,
        const SizedBox(height: 4),
        Text(
          spec.alt,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontStyle: FontStyle.italic,
            fontSize: math.max(11.5, fontSize - 2),
            color: textColor.withValues(alpha: 0.78),
          ),
        ),
      ],
    );
  }

  static final RegExp _pageBreakRegex = RegExp(
    r'^\s*(?:<!--\s*pagebreak\s*-->|\\pagebreak|<div\s+style="page-break-after:\s*always;?">\s*</div>)\s*$',
    caseSensitive: false,
    multiLine: true,
  );

  @override
  Widget build(BuildContext context) {
    // Schneller Pfad: Wenn weder float-Bilder noch Seitenumbrüche vorhanden sind, Standard-Markdown nutzen
    if (!FloatingImageSpec.floatMarkdownRegex.hasMatch(data) &&
        !_pageBreakRegex.hasMatch(data)) {
      return Markdown(
        data: data,
        selectable: true,
        imageBuilder: imageBuilder,
        styleSheet: styleSheet,
      );
    }

    final blocks = _parseFlowBlocks(data);
    final totalPages = blocks.where((b) => b.isPageBreak).length + 1;
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: blocks.length,
      itemBuilder: (context, index) {
        final block = blocks[index];
        if (block.isPageBreak) {
          return PageBreakDivider(
            pageNumber: block.pageNumberAfterBreak ?? 2,
            totalPages: totalPages,
            textColor: textColor,
          );
        }
        if (block.floatSpec == null) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: MarkdownBody(
              data: block.markdownText,
              selectable: true,
              imageBuilder: imageBuilder,
              styleSheet: styleSheet,
            ),
          );
        }

        final spec = block.floatSpec!;
        if (spec.align == ImageFloatAlign.center ||
            block.markdownText.trim().isEmpty) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(width: spec.width, child: _buildCaptionedImage(spec)),
                if (block.markdownText.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: MarkdownBody(
                      data: block.markdownText,
                      selectable: true,
                      imageBuilder: imageBuilder,
                      styleSheet: styleSheet,
                    ),
                  ),
                ],
              ],
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: _TextWrapAroundImage(
            spec: spec,
            text: block.markdownText,
            imageWidget: _buildCaptionedImage(spec),
            textStyle: TextStyle(
              color: textColor,
              fontSize: fontSize,
              height: 1.5,
            ),
          ),
        );
      },
    );
  }

  List<_FlowBlock> _parseFlowBlocks(String markdown) {
    final lines = markdown.split('\n');
    final blocks = <_FlowBlock>[];
    final buffer = <String>[];

    void flushBuffer() {
      if (buffer.isNotEmpty) {
        final content = buffer.join('\n').trim();
        if (content.isNotEmpty) {
          blocks.add(_FlowBlock(markdownText: content));
        }
        buffer.clear();
      }
    }

    var i = 0;
    var currentPage = 1;
    while (i < lines.length) {
      if (_pageBreakRegex.hasMatch(lines[i])) {
        flushBuffer();
        currentPage++;
        blocks.add(
          _FlowBlock(
            markdownText: '',
            isPageBreak: true,
            pageNumberAfterBreak: currentPage,
          ),
        );
        i++;
        continue;
      }
      final spec = FloatingImageSpec.tryParseLine(lines[i]);
      if (spec != null) {
        flushBuffer();
        i++;
        final wrapLines = <String>[];
        while (i < lines.length) {
          final l = lines[i];
          if (_pageBreakRegex.hasMatch(l)) break;
          if (FloatingImageSpec.tryParseLine(l) != null) break;
          if (l.trim().startsWith('#') && wrapLines.isNotEmpty) break;
          if (l.trim() == '---' && wrapLines.isNotEmpty) break;
          if (l.trim().isEmpty) {
            if (wrapLines.isNotEmpty) {
              wrapLines.add('');
            }
          } else {
            wrapLines.add(l);
          }
          i++;
        }
        blocks.add(
          _FlowBlock(
            floatSpec: spec,
            markdownText: wrapLines.join('\n').trim(),
          ),
        );
      } else {
        buffer.add(lines[i]);
        i++;
      }
    }

    flushBuffer();
    return blocks;
  }
}

/// Zeigt in der Markdown-Vorschau einen Seitenumbruch inkl. Seitennummer-Badge
/// (z. B. „Seitenumbruch“ + „Seite 2 / 3“).
class PageBreakDivider extends StatelessWidget {
  final int pageNumber;
  final int totalPages;
  final Color textColor;

  const PageBreakDivider({
    super.key,
    required this.pageNumber,
    required this.totalPages,
    required this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    final muted = textColor.withValues(alpha: 0.48);
    final badgeBg = textColor.withValues(alpha: 0.08);
    final badgeBorder = textColor.withValues(alpha: 0.2);

    return Padding(
      key: const Key('preview_pagebreak_indicator'),
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Expanded(child: Divider(color: muted, thickness: 1)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.insert_page_break_outlined,
                  size: 14,
                  color: muted,
                ),
                const SizedBox(width: 4),
                Text(
                  'Seitenumbruch',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontStyle: FontStyle.italic,
                    color: muted,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  key: Key('preview_pagebreak_number_$pageNumber'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: badgeBorder),
                  ),
                  child: Text(
                    'Seite $pageNumber / $totalPages',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: textColor.withValues(alpha: 0.72),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(child: Divider(color: muted, thickness: 1)),
        ],
      ),
    );
  }
}

class _FlowBlock {
  final FloatingImageSpec? floatSpec;
  final String markdownText;
  final bool isPageBreak;
  final int? pageNumberAfterBreak;

  const _FlowBlock({
    this.floatSpec,
    required this.markdownText,
    this.isPageBreak = false,
    this.pageNumberAfterBreak,
  });
}

/// Berechnet per `TextPainter` exakt, wie viel Text neben den Bildrahmen passt,
/// und lässt den restlichen Text darunter in voller Breite weiterfließen.
class _TextWrapAroundImage extends StatelessWidget {
  final FloatingImageSpec spec;
  final String text;
  final Widget imageWidget;
  final TextStyle textStyle;

  const _TextWrapAroundImage({
    required this.spec,
    required this.text,
    required this.imageWidget,
    required this.textStyle,
  });

  static final RegExp _inlineRegex = RegExp(
    r'(\*\*\*(.+?)\*\*\*)'
    r'|(\*\*(.+?)\*\*)'
    r'|(__(.+?)__)'
    r'|(\*(?!\s)(.+?)(?<!\s)\*)'
    r'|(`([^`]+)`)'
    r'|(~~(.+?)~~)',
  );

  List<TextSpan> _parseInlineSpans(String raw, TextStyle base) {
    final spans = <TextSpan>[];
    var currentIndex = 0;

    for (final match in _inlineRegex.allMatches(raw)) {
      if (match.start > currentIndex) {
        spans.add(
          TextSpan(text: raw.substring(currentIndex, match.start), style: base),
        );
      }
      if (match.group(2) != null) {
        spans.add(
          TextSpan(
            text: match.group(2),
            style: base.copyWith(
              fontWeight: FontWeight.bold,
              fontStyle: FontStyle.italic,
            ),
          ),
        );
      } else if (match.group(4) != null || match.group(6) != null) {
        spans.add(
          TextSpan(
            text: match.group(4) ?? match.group(6),
            style: base.copyWith(fontWeight: FontWeight.bold),
          ),
        );
      } else if (match.group(8) != null) {
        spans.add(
          TextSpan(
            text: match.group(8),
            style: base.copyWith(fontStyle: FontStyle.italic),
          ),
        );
      } else if (match.group(10) != null) {
        spans.add(
          TextSpan(
            text: match.group(10),
            style: base.copyWith(
              fontFamily: 'monospace',
              backgroundColor: base.color?.withValues(alpha: 0.08),
            ),
          ),
        );
      } else if (match.group(12) != null) {
        spans.add(
          TextSpan(
            text: match.group(12),
            style: base.copyWith(decoration: TextDecoration.lineThrough),
          ),
        );
      }
      currentIndex = match.end;
    }

    if (currentIndex < raw.length) {
      spans.add(TextSpan(text: raw.substring(currentIndex), style: base));
    }
    if (spans.isEmpty) {
      spans.add(TextSpan(text: raw, style: base));
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    const double gap = 14.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final totalWidth = constraints.maxWidth;
        final imgWidth = math.min(spec.width, totalWidth * 0.52);
        final estimatedImgHeight =
            imgWidth * 0.75 + (spec.hasCaption ? 34 : 12);
        final sideWidth = math.max(80.0, totalWidth - imgWidth - gap);

        final painter = TextPainter(
          text: TextSpan(text: text, style: textStyle),
          textDirection: Directionality.of(context),
        )..layout(maxWidth: sideWidth);

        int splitIndex = text.length;
        if (painter.height > estimatedImgHeight) {
          final pos = painter.getPositionForOffset(
            Offset(sideWidth, estimatedImgHeight),
          );
          var idx = pos.offset.clamp(0, text.length);
          if (idx > 0 && idx < text.length) {
            final lastSpace = text.lastIndexOf(RegExp(r'\s'), idx);
            if (lastSpace > 0) {
              idx = lastSpace;
            }
          }
          splitIndex = idx;
        }

        final besideText = text.substring(0, splitIndex).trimRight();
        final belowText = splitIndex < text.length
            ? text.substring(splitIndex).trimLeft()
            : '';

        final imageBox = SizedBox(width: imgWidth, child: imageWidget);
        final besideWidget = Expanded(
          child: SelectableText.rich(
            TextSpan(children: _parseInlineSpans(besideText, textStyle)),
          ),
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: spec.align == ImageFloatAlign.left
                  ? [imageBox, const SizedBox(width: gap), besideWidget]
                  : [besideWidget, const SizedBox(width: gap), imageBox],
            ),
            if (belowText.isNotEmpty) ...[
              const SizedBox(height: 6),
              SelectableText.rich(
                TextSpan(children: _parseInlineSpans(belowText, textStyle)),
              ),
            ],
          ],
        );
      },
    );
  }
}
