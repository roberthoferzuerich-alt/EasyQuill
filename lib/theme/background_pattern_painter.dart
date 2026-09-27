import 'package:flutter/material.dart';

class BackgroundPatternPainter extends CustomPainter {
  final bool isLines;
  final bool isGrid;
  final bool isDots;
  final bool isMusic;
  final bool isCornell;
  final Color backgroundColor;
  final bool isCard; // Passt die Offsets für kleinere Kacheln vs. Vollbild-Editor an
  final double? customOpacity;

  BackgroundPatternPainter({
    required this.isLines,
    required this.isGrid,
    required this.isDots,
    required this.isMusic,
    required this.isCornell,
    required this.backgroundColor,
    this.isCard = false,
    this.customOpacity,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final isDark = backgroundColor.computeLuminance() < 0.5;

    final opacity = customOpacity ?? (isDark ? 0.25 : 0.15);
    final marginOpacity = customOpacity ?? (isDark ? 0.5 : 0.4);
    final dotOpacity = customOpacity ?? (isDark ? 0.3 : 0.15);
    final strongOpacity = customOpacity ?? (isDark ? 0.35 : 0.25);

    final lineColor = isDark
        ? Colors.white.withOpacity(opacity)
        : Colors.blue.withOpacity(opacity);
    final marginColor = isDark
        ? Colors.redAccent.withOpacity(marginOpacity)
        : Colors.red.withOpacity(marginOpacity);
    final dotColor = isDark
        ? Colors.white.withOpacity(dotOpacity)
        : Colors.black.withOpacity(dotOpacity);
    final strongLineColor = isDark
        ? Colors.white.withOpacity(strongOpacity)
        : Colors.black.withOpacity(strongOpacity);

    final paint = Paint()
      ..color = lineColor
      ..strokeWidth = 1.0;

    if (isLines) {
      final startY = isCard ? 35.0 : 45.0;
      final marginX = isCard ? 40.0 : 60.0;
      
      for (double y = startY; y < size.height; y += 28) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
      }
      
      final marginPaint = Paint()
        ..color = marginColor
        ..strokeWidth = 1.5;
      canvas.drawLine(
        Offset(marginX, 0),
        Offset(marginX, size.height),
        marginPaint,
      );
    } else if (isGrid) {
      for (double x = 0; x < size.width; x += 26) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
      }
      for (double y = 0; y < size.height; y += 26) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
      }
    } else if (isDots) {
      final dotPaint = Paint()..color = dotColor;
      final startOffset = isCard ? 15.0 : 20.0;
      
      for (double x = startOffset; x < size.width; x += 26) {
        for (double y = startOffset; y < size.height; y += 26) {
          canvas.drawCircle(Offset(x, y), 1.5, dotPaint);
        }
      }
    } else if (isMusic) {
      final musicPaint = Paint()
        ..color = strongLineColor
        ..strokeWidth = 1.0;
        
      final startY = isCard ? 40.0 : 80.0;
      final musicRowSpacing = isCard ? 80.0 : 100.0;
      final lineSpacing = isCard ? 8.0 : 10.0;
      
      for (double y = startY; y < size.height; y += musicRowSpacing) {
        for (int i = 0; i < 5; i++) {
          double lineY = y + (i * lineSpacing);
          if (lineY < size.height) {
            canvas.drawLine(
              Offset(0, lineY),
              Offset(size.width, lineY),
              musicPaint,
            );
          }
        }
      }
    } else if (isCornell) {
      final cornellPaint = Paint()
        ..color = strongLineColor
        ..strokeWidth = 2.0;
        
      final bottomOffset = isCard ? 40.0 : 150.0;
      
      canvas.drawLine(
        Offset(size.width * 0.3, 0),
        Offset(size.width * 0.3, size.height - bottomOffset),
        cornellPaint,
      );
      canvas.drawLine(
        Offset(0, size.height - bottomOffset),
        Offset(size.width, size.height - bottomOffset),
        cornellPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant BackgroundPatternPainter oldDelegate) {
    return oldDelegate.isLines != isLines ||
        oldDelegate.isGrid != isGrid ||
        oldDelegate.isDots != isDots ||
        oldDelegate.isMusic != isMusic ||
        oldDelegate.isCornell != isCornell ||
        oldDelegate.backgroundColor != backgroundColor ||
        oldDelegate.isCard != isCard ||
        oldDelegate.customOpacity != customOpacity;
  }
}
