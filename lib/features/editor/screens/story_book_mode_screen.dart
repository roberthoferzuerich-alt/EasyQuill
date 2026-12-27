import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import '../../../data/services/pdf_export_helper.dart';
import '../../../data/services/tts_service.dart';
import '../widgets/floating_image_frame.dart';

enum BookReadingTheme { sepia, night, light }

/// Ruhiger Vollbild-Vorlese- & Buchmodus für abendliche Geschichten auf Tablet & Desktop.
/// Blättert seitenweise an den `<!-- pagebreak -->`-Umbrüchen und bietet
/// Sepia-/Nachtlicht-/Hell-Design, Schriftgrößen-Regler sowie 1-Klick-Vorlesen.
class StoryBookModeScreen extends StatefulWidget {
  final String title;
  final String author;
  final String markdownText;
  final MarkdownImageBuilder imageBuilder;

  const StoryBookModeScreen({
    super.key,
    required this.title,
    required this.author,
    required this.markdownText,
    required this.imageBuilder,
  });

  /// Teilt einen Markdown-Text an den expliziten Seitenumbruch-Markern in Seiten auf.
  static List<String> splitIntoPages(String markdown) {
    final parts = markdown
        .split(PdfExportHelper.pageBreakLineRegex)
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();
    return parts.isEmpty ? [markdown.trim()] : parts;
  }

  @override
  State<StoryBookModeScreen> createState() => _StoryBookModeScreenState();
}

class _StoryBookModeScreenState extends State<StoryBookModeScreen> {
  late final List<String> _pages;
  late final PageController _pageController;
  int _currentPage = 0;
  double _fontSize = 20.0;
  BookReadingTheme _theme = BookReadingTheme.sepia;
  bool _isSpeaking = false;
  TtsStoryPreset _ttsPreset = TtsStoryPreset.maerlitante;
  String? _ttsVoiceName;

  @override
  void initState() {
    super.initState();
    _pages = StoryBookModeScreen.splitIntoPages(widget.markdownText);
    _pageController = PageController();
    _loadTtsPrefs();
  }

  Future<void> _loadTtsPrefs() async {
    final prefs = await TtsService.loadPreferences();
    if (!mounted) return;
    setState(() {
      _ttsPreset = prefs.preset;
      _ttsVoiceName = prefs.voiceName;
    });
  }

  void _cycleTtsPreset() {
    final values = TtsStoryPreset.values;
    final next = values[(values.indexOf(_ttsPreset) + 1) % values.length];
    setState(() => _ttsPreset = next);
    TtsService.savePreferences(preset: next, voiceName: _ttsVoiceName);
    if (_isSpeaking) {
      _toggleSpeakCurrentPage().then((_) {
        if (mounted) _toggleSpeakCurrentPage();
      });
    }
  }

  @override
  void dispose() {
    if (_isSpeaking) {
      TtsService.stop();
    }
    _pageController.dispose();
    super.dispose();
  }

  Color get _bgColor {
    switch (_theme) {
      case BookReadingTheme.sepia:
        return const Color(0xFFFBF5E6);
      case BookReadingTheme.night:
        return const Color(0xFF191A1F);
      case BookReadingTheme.light:
        return Colors.white;
    }
  }

  Color get _textColor {
    switch (_theme) {
      case BookReadingTheme.sepia:
        return const Color(0xFF3B2F23);
      case BookReadingTheme.night:
        return const Color(0xFFEAE3D2);
      case BookReadingTheme.light:
        return const Color(0xFF1E1E1E);
    }
  }

  Color get _accentColor {
    switch (_theme) {
      case BookReadingTheme.sepia:
        return const Color(0xFF8C5A2B);
      case BookReadingTheme.night:
        return const Color(0xFFD8B26E);
      case BookReadingTheme.light:
        return const Color(0xFF5D4037);
    }
  }

  Future<void> _toggleSpeakCurrentPage() async {
    if (_isSpeaking) {
      await TtsService.stop();
      if (mounted) setState(() => _isSpeaking = false);
      return;
    }
    final clean = TtsService.prepareStorySpeechText(
      _pages[_currentPage],
      preset: _ttsPreset,
    );
    if (clean.isEmpty) return;
    setState(() => _isSpeaking = true);
    final ok = await TtsService.speak(
      clean,
      rate: _ttsPreset.defaultRate,
      pitch: _ttsPreset.pitch,
      lang: _ttsPreset.preferredLang,
      voiceName: _ttsVoiceName,
      preferFemale: _ttsPreset.preferFemale,
      onComplete: () {
        if (mounted) setState(() => _isSpeaking = false);
      },
    );
    if (!ok && mounted) {
      setState(() => _isSpeaking = false);
    }
  }

  void _goToPage(int index) {
    if (index < 0 || index >= _pages.length) return;
    if (_isSpeaking) {
      TtsService.stop();
      _isSpeaking = false;
    }
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  void _cycleTheme() {
    setState(() {
      switch (_theme) {
        case BookReadingTheme.sepia:
          _theme = BookReadingTheme.night;
          break;
        case BookReadingTheme.night:
          _theme = BookReadingTheme.light;
          break;
        case BookReadingTheme.light:
          _theme = BookReadingTheme.sepia;
          break;
      }
    });
  }

  String get _themeLabel {
    switch (_theme) {
      case BookReadingTheme.sepia:
        return 'Sepia';
      case BookReadingTheme.night:
        return 'Nachtlicht';
      case BookReadingTheme.light:
        return 'Hell';
    }
  }

  IconData get _themeIcon {
    switch (_theme) {
      case BookReadingTheme.sepia:
        return Icons.wb_twilight;
      case BookReadingTheme.night:
        return Icons.nightlight_round;
      case BookReadingTheme.light:
        return Icons.wb_sunny_outlined;
    }
  }

  MarkdownStyleSheet _buildStyleSheet() {
    return MarkdownStyleSheet(
      p: TextStyle(
        color: _textColor,
        fontSize: _fontSize,
        height: 1.65,
      ),
      h1: TextStyle(
        color: _textColor,
        fontSize: _fontSize + 9,
        fontWeight: FontWeight.bold,
        height: 1.35,
      ),
      h2: TextStyle(
        color: _accentColor,
        fontSize: _fontSize + 5,
        fontWeight: FontWeight.bold,
        height: 1.4,
      ),
      h3: TextStyle(
        color: _textColor,
        fontSize: _fontSize + 2,
        fontWeight: FontWeight.w600,
      ),
      em: TextStyle(
        color: _textColor.withValues(alpha: 0.85),
        fontStyle: FontStyle.italic,
      ),
      strong: TextStyle(
        color: _textColor,
        fontWeight: FontWeight.bold,
      ),
      listBullet: TextStyle(color: _accentColor, fontSize: _fontSize),
      blockquoteDecoration: BoxDecoration(
        color: _accentColor.withValues(alpha: 0.08),
        border: Border(left: BorderSide(color: _accentColor, width: 3.5)),
        borderRadius: BorderRadius.circular(6),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = _pages.length;
    return Scaffold(
      key: const Key('story_book_mode_screen'),
      backgroundColor: _bgColor,
      body: SafeArea(
        child: Column(
          children: [
            // Dezente obere Buch-Leiste
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: Row(
                children: [
                  IconButton(
                    key: const Key('book_mode_close_button'),
                    tooltip: 'Buchmodus schließen',
                    icon: Icon(Icons.close, color: _textColor),
                    onPressed: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title.trim().isEmpty
                              ? 'Vorlesemodus'
                              : widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: _textColor,
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        if (widget.author.trim().isNotEmpty)
                          Text(
                            widget.author,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: _textColor.withValues(alpha: 0.65),
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: const Key('book_mode_font_dec'),
                    tooltip: 'Schrift kleiner',
                    icon: Icon(Icons.text_decrease, color: _textColor, size: 20),
                    onPressed: _fontSize > 15
                        ? () => setState(() => _fontSize -= 2)
                        : null,
                  ),
                  IconButton(
                    key: const Key('book_mode_font_inc'),
                    tooltip: 'Schrift größer',
                    icon: Icon(Icons.text_increase, color: _textColor, size: 20),
                    onPressed: _fontSize < 30
                        ? () => setState(() => _fontSize += 2)
                        : null,
                  ),
                  ActionChip(
                    key: const Key('book_mode_theme_toggle'),
                    visualDensity: VisualDensity.compact,
                    backgroundColor: _accentColor.withValues(alpha: 0.14),
                    side: BorderSide(
                      color: _accentColor.withValues(alpha: 0.35),
                    ),
                    avatar: Icon(_themeIcon, size: 15, color: _accentColor),
                    label: Text(
                      _themeLabel,
                      style: TextStyle(
                        fontSize: 12,
                        color: _textColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onPressed: _cycleTheme,
                  ),
                ],
              ),
            ),
            Divider(
              height: 1,
              color: _textColor.withValues(alpha: 0.12),
            ),
            // Seitenweises Blättern
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                itemCount: total,
                onPageChanged: (idx) {
                  if (_isSpeaking) {
                    TtsService.stop();
                  }
                  setState(() {
                    _currentPage = idx;
                    _isSpeaking = false;
                  });
                },
                itemBuilder: (context, index) => Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                      child: WrappingMarkdownPreview(
                        data: _pages[index],
                        styleSheet: _buildStyleSheet(),
                        imageBuilder: widget.imageBuilder,
                        textColor: _textColor,
                        fontSize: _fontSize,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // Untere Blätter- & Vorlese-Leiste
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              decoration: BoxDecoration(
                color: _bgColor,
                border: Border(
                  top: BorderSide(color: _textColor.withValues(alpha: 0.12)),
                ),
              ),
              child: Row(
                children: [
                  OutlinedButton.icon(
                    key: const Key('book_mode_prev_page'),
                    onPressed: _currentPage > 0
                        ? () => _goToPage(_currentPage - 1)
                        : null,
                    icon: Icon(
                      Icons.chevron_left,
                      color: _currentPage > 0
                          ? _textColor
                          : _textColor.withValues(alpha: 0.3),
                    ),
                    label: Text(
                      'Zurück',
                      style: TextStyle(
                        color: _currentPage > 0
                            ? _textColor
                            : _textColor.withValues(alpha: 0.3),
                      ),
                    ),
                  ),
                  const Spacer(),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Seite ${_currentPage + 1} / $total',
                        key: const Key('book_mode_page_indicator'),
                        style: TextStyle(
                          color: _textColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 13.5,
                        ),
                      ),
                    ],
                  ),
                  if (TtsService.isSupported) ...[
                    const SizedBox(width: 10),
                    Tooltip(
                      message: _ttsPreset.subtitle,
                      child: ActionChip(
                        key: const Key('book_mode_tts_preset_toggle'),
                        visualDensity: VisualDensity.compact,
                        backgroundColor: _accentColor.withValues(alpha: 0.12),
                        side: BorderSide(
                          color: _accentColor.withValues(alpha: 0.3),
                        ),
                        label: Text(
                          _ttsPreset.label,
                          style: TextStyle(
                            fontSize: 12,
                            color: _textColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onPressed: _cycleTtsPreset,
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonalIcon(
                      key: const Key('book_mode_tts_button'),
                      style: FilledButton.styleFrom(
                        backgroundColor: _accentColor.withValues(alpha: 0.18),
                        foregroundColor: _textColor,
                      ),
                      icon: Icon(
                        _isSpeaking
                            ? Icons.stop_rounded
                            : Icons.record_voice_over,
                        size: 18,
                      ),
                      label: Text(_isSpeaking ? 'Stopp' : 'Vorlesen'),
                      onPressed: _toggleSpeakCurrentPage,
                    ),
                  ],
                  const Spacer(),
                  FilledButton.icon(
                    key: const Key('book_mode_next_page'),
                    style: FilledButton.styleFrom(
                      backgroundColor: _accentColor,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: _currentPage < total - 1
                        ? () => _goToPage(_currentPage + 1)
                        : null,
                    icon: const Icon(Icons.chevron_right),
                    label: const Text('Weiter'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
