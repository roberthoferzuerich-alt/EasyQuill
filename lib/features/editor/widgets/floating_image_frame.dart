import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import '../../../data/services/markdown_image_store.dart';

enum ImageFloatAlign { left, right, center }

/// Beschreibt ein im Markdown verankertes Bild mit optionalem Textumfluss:
/// `![Bild|float=left,width=220](eqimg://bild_...)`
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

  String get alignToken => switch (align) {
    ImageFloatAlign.left => 'left',
    ImageFloatAlign.right => 'right',
    ImageFloatAlign.center => 'center',
  };

  String toMarkdown() {
    final cleanAlt = alt.trim().isEmpty ? 'Bild' : alt.trim();
    return '![$cleanAlt|float=$alignToken,width=${width.round()}]($source)';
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

  /// Wandelt alle `![Alt|float=...,width=...](src)` im Markdown in HTML-`<img>`
  /// mit echtem CSS-`float` um (für den HTML-Export).
  static String replaceWithHtmlFloats(String markdown) {
    return markdown.replaceAllMapped(floatMarkdownRegex, (m) {
      final spec = fromMatch(m);
      final w = spec.width.round();
      final style = switch (spec.align) {
        ImageFloatAlign.left =>
          'float: left; width: ${w}px; max-width: 55%; margin: 4px 16px 12px 0; border-radius: 8px;',
        ImageFloatAlign.right =>
          'float: right; width: ${w}px; max-width: 55%; margin: 4px 0 12px 16px; border-radius: 8px;',
        ImageFloatAlign.center =>
          'display: block; width: ${w}px; max-width: 100%; margin: 12px auto; border-radius: 8px;',
      };
      return '<img src="${spec.source}" alt="${spec.alt}" style="$style" />';
    });
  }
}

/// Frei beweglicher, skalierbarer Bildrahmen über dem Dokument.
/// Beim Tippen auf „Fixieren“ wird die gewünschte Ausrichtung (Links/Rechts/Zentriert),
/// Breite und vertikale Position (0.0–1.0) zurückgegeben.
class FloatingImageOverlay extends StatefulWidget {
  final String imageSource;
  final VoidCallback onCancel;
  final void Function({
    required ImageFloatAlign align,
    required double width,
    required double verticalFraction,
  }) onFix;

  const FloatingImageOverlay({
    super.key,
    required this.imageSource,
    required this.onCancel,
    required this.onFix,
  });

  @override
  State<FloatingImageOverlay> createState() => _FloatingImageOverlayState();
}

class _FloatingImageOverlayState extends State<FloatingImageOverlay> {
  Offset _position = const Offset(24, 48);
  double _frameWidth = 200;
  ImageFloatAlign _align = ImageFloatAlign.left;
  bool _manualAlignSelected = false;

  Widget _buildImagePreview() {
    final source = widget.imageSource;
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

  String _alignLabel(ImageFloatAlign align) => switch (align) {
    ImageFloatAlign.left => 'Links (Text fließt rechts)',
    ImageFloatAlign.right => 'Rechts (Text fließt links)',
    ImageFloatAlign.center => 'Zentriert (Block)',
  };

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth;
        final maxH = constraints.maxHeight;
        final clampedWidth = _frameWidth
            .clamp(110.0, math.min(340.0, maxW - 32))
            .toDouble();
        final frameHeight = clampedWidth * 0.72;
        final dx = _position.dx
            .clamp(8.0, math.max(8.0, maxW - clampedWidth - 8))
            .toDouble();
        final dy = _position.dy
            .clamp(56.0, math.max(56.0, maxH - frameHeight - 64))
            .toDouble();

        return Stack(
          children: [
            // Dezente Abdunklung als Hinweis, dass der Rahmen positioniert wird
            Positioned.fill(
              child: IgnorePointer(
                child: Container(color: Colors.black.withValues(alpha: 0.14)),
              ),
            ),

            // Obere Steuerleiste für den fliegenden Rahmen
            Positioned(
              top: 8,
              left: 12,
              right: 12,
              child: Material(
                elevation: 4,
                borderRadius: BorderRadius.circular(14),
                color: colorScheme.surface,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.open_with,
                            size: 18,
                            color: colorScheme.primary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _alignLabel(_align),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 4,
                        children: [
                          ChoiceChip(
                            label: const Text('Links', style: TextStyle(fontSize: 11.5)),
                            visualDensity: VisualDensity.compact,
                            selected: _align == ImageFloatAlign.left,
                            onSelected: (_) => setState(() {
                              _align = ImageFloatAlign.left;
                              _manualAlignSelected = true;
                              _position = Offset(16, dy);
                            }),
                          ),
                          ChoiceChip(
                            label: const Text('Zentriert', style: TextStyle(fontSize: 11.5)),
                            visualDensity: VisualDensity.compact,
                            selected: _align == ImageFloatAlign.center,
                            onSelected: (_) => setState(() {
                              _align = ImageFloatAlign.center;
                              _manualAlignSelected = true;
                              _position = Offset((maxW - clampedWidth) / 2, dy);
                            }),
                          ),
                          ChoiceChip(
                            label: const Text('Rechts', style: TextStyle(fontSize: 11.5)),
                            visualDensity: VisualDensity.compact,
                            selected: _align == ImageFloatAlign.right,
                            onSelected: (_) => setState(() {
                              _align = ImageFloatAlign.right;
                              _manualAlignSelected = true;
                              _position = Offset(maxW - clampedWidth - 16, dy);
                            }),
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
                              final usableH = math.max(1.0, maxH - 120.0);
                              final frac = ((dy - 56.0) / usableH).clamp(0.0, 1.0);
                              widget.onFix(
                                align: _align,
                                width: clampedWidth,
                                verticalFraction: frac,
                              );
                            },
                            icon: const Icon(Icons.push_pin, size: 16),
                            label: const Text('Fixieren'),
                          ),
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
              width: clampedWidth,
              height: frameHeight,
              child: GestureDetector(
                key: const Key('floating_frame_draggable'),
                onPanUpdate: (details) {
                  setState(() {
                    final nextX = (dx + details.delta.dx)
                        .clamp(8.0, math.max(8.0, maxW - clampedWidth - 8))
                        .toDouble();
                    final nextY = (dy + details.delta.dy)
                        .clamp(56.0, math.max(56.0, maxH - frameHeight - 64))
                        .toDouble();
                    _position = Offset(nextX, nextY);

                    if (!_manualAlignSelected) {
                      final centerX = nextX + clampedWidth / 2;
                      if (centerX < maxW * 0.36) {
                        _align = ImageFloatAlign.left;
                      } else if (centerX > maxW * 0.64) {
                        _align = ImageFloatAlign.right;
                      } else {
                        _align = ImageFloatAlign.center;
                      }
                    }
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
                        _buildImagePreview(),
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
                              'Ziehen • ${clampedWidth.round()} px',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        // Skalier-Griff unten rechts
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onPanUpdate: (details) {
                              setState(() {
                                _frameWidth = (_frameWidth + details.delta.dx)
                                    .clamp(110.0, math.min(340.0, maxW - 32));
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
/// (`![Bild|float=left,width=220](...)` und `float=right`).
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

  @override
  Widget build(BuildContext context) {
    // Schneller Pfad: Wenn keine float-Bilder vorhanden sind, Standard-Markdown nutzen
    if (!FloatingImageSpec.floatMarkdownRegex.hasMatch(data)) {
      return Markdown(
        data: data,
        selectable: true,
        imageBuilder: imageBuilder,
        styleSheet: styleSheet,
      );
    }

    final blocks = _parseFlowBlocks(data);
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: blocks.length,
      itemBuilder: (context, index) {
        final block = blocks[index];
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
                SizedBox(
                  width: spec.width,
                  child: imageBuilder(Uri.parse(spec.source), null, spec.alt),
                ),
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
            imageWidget: imageBuilder(Uri.parse(spec.source), null, spec.alt),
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
    while (i < lines.length) {
      final spec = FloatingImageSpec.tryParseLine(lines[i]);
      if (spec != null) {
        flushBuffer();
        i++;
        // Nachfolgenden Text-Absatz (bis zur nächsten Überschrift/Float/Trennlinie) einsammeln
        final wrapLines = <String>[];
        while (i < lines.length) {
          final l = lines[i];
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

class _FlowBlock {
  final FloatingImageSpec? floatSpec;
  final String markdownText;

  const _FlowBlock({this.floatSpec, required this.markdownText});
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

  @override
  Widget build(BuildContext context) {
    const double gap = 14.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final totalWidth = constraints.maxWidth;
        final imgWidth = math.min(spec.width, totalWidth * 0.52);
        final estimatedImgHeight = imgWidth * 0.75 + 12;
        final sideWidth = math.max(80.0, totalWidth - imgWidth - gap);

        // Berechne Umbruch-Position neben dem Bild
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
          // Auf Wortgrenze zurückgehen, damit kein Wort zerrissen wird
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
          child: SelectableText(besideText, style: textStyle),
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
              SelectableText(belowText, style: textStyle),
            ],
          ],
        );
      },
    );
  }
}
