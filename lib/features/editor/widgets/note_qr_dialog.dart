import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr/qr.dart';

/// Zeigt eine Notiz als scannbaren QR-Code an (PC ↔ Tablet / Smartphone),
/// komplett ohne native Plugins über pure-Dart `package:qr`.
class NoteQrDialog extends StatelessWidget {
  final String title;
  final String bodyText;

  static const int maxQrChars = 1600;

  const NoteQrDialog({
    super.key,
    required this.title,
    required this.bodyText,
  });

  /// Erzeugt den kompakten QR-Nutztext (bei sehr langen Texten gekürzt mit Hinweis).
  static ({String payload, bool wasTruncated}) buildPayload({
    required String title,
    required String bodyText,
  }) {
    final cleanTitle = title.trim().isEmpty ? 'EasyQuill Notiz' : title.trim();
    // Eingebettete Bild-Referenzen/Base64 entfernen, damit der QR-Code kompakt bleibt
    final cleanBody = bodyText
        .replaceAll(RegExp(r'!\[[^\]]*\]\(data:image/[^)]+\)'), '[Bild]')
        .replaceAll(RegExp(r'!\[[^\]]*\]\(eqimg://[^)]+\)'), '[Bild]')
        .trim();
    final full = cleanBody.isEmpty ? cleanTitle : '$cleanTitle\n\n$cleanBody';
    if (full.length <= maxQrChars) {
      return (payload: full, wasTruncated: false);
    }
    return (
      payload: '${full.substring(0, maxQrChars - 3)}...',
      wasTruncated: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final built = buildPayload(title: title, bodyText: bodyText);

    QrImage? qrImage;
    try {
      final qrCode = QrCode.fromData(
        data: built.payload,
        errorCorrectLevel: QrErrorCorrectLevel.L,
      );
      qrImage = QrImage(qrCode);
    } catch (_) {
      qrImage = null;
    }

    return AlertDialog(
      key: const Key('note_qr_dialog'),
      title: Row(
        children: [
          Icon(Icons.qr_code_2, color: colorScheme.primary),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'Per QR-Code übertragen',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 340,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title.trim().isEmpty ? 'Unbenannte Notiz' : title.trim(),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 12),
              if (qrImage != null)
                Container(
                  key: const Key('note_qr_canvas'),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: colorScheme.outlineVariant,
                    ),
                  ),
                  child: SizedBox(
                    width: 230,
                    height: 230,
                    child: CustomPaint(
                      painter: _QrCodePainter(qrImage),
                    ),
                  ),
                )
              else
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Der Text ist zu groß für einen einzelnen QR-Code. Nutze bitte „Android ↔ WebApp kopieren“ im Hauptmenü.',
                    textAlign: TextAlign.center,
                  ),
                ),
              const SizedBox(height: 10),
              Text(
                '${built.payload.length} Zeichen im QR-Code',
                style: TextStyle(
                  fontSize: 12,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              if (built.wasTruncated) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.orange.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'Hinweis: Sehr langer Text wurde für den QR-Code auf 1.600 Zeichen gekürzt. Für komplette Geschichten mit Bildern nutze im Hauptmenü „Android ↔ WebApp kopieren“.',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton.icon(
          key: const Key('note_qr_copy_button'),
          icon: const Icon(Icons.copy_rounded, size: 17),
          label: const Text('Text kopieren'),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: built.payload));
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Text in Zwischenablage kopiert'),
                duration: Duration(seconds: 2),
              ),
            );
          },
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Schließen'),
        ),
      ],
    );
  }
}

class _QrCodePainter extends CustomPainter {
  final QrImage qrImage;

  _QrCodePainter(this.qrImage);

  @override
  void paint(Canvas canvas, Size size) {
    final count = qrImage.moduleCount;
    if (count <= 0) return;
    final moduleSize = size.width / count;
    final paint = Paint()
      ..color = Colors.black
      ..style = PaintingStyle.fill;

    for (var row = 0; row < count; row++) {
      for (var col = 0; col < count; col++) {
        if (qrImage.isDark(row, col)) {
          canvas.drawRect(
            Rect.fromLTWH(
              col * moduleSize,
              row * moduleSize,
              moduleSize + 0.35,
              moduleSize + 0.35,
            ),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _QrCodePainter oldDelegate) =>
      oldDelegate.qrImage != qrImage;
}
