import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show compute, kIsWeb;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

class _ImageProcessRequest {
  final Uint8List sourceBytes;
  final int rotationDegrees;
  final double cropLeft;
  final double cropRight;
  final double cropTop;
  final double cropBottom;
  final int? targetMaxWebWidth;
  final double scaleFactor;
  final bool isFinalSave;
  final bool encodeAsJpeg;

  const _ImageProcessRequest({
    required this.sourceBytes,
    required this.rotationDegrees,
    required this.cropLeft,
    required this.cropRight,
    required this.cropTop,
    required this.cropBottom,
    required this.targetMaxWebWidth,
    required this.scaleFactor,
    required this.isFinalSave,
    this.encodeAsJpeg = false,
  });
}

class _ImageProcessResult {
  final Uint8List bytes;
  final int width;
  final int height;

  const _ImageProcessResult({
    required this.bytes,
    required this.width,
    required this.height,
  });
}

class _ImageDimensions {
  final int width;
  final int height;

  const _ImageDimensions(this.width, this.height);
}

_ImageDimensions? _decodeDimensionsTask(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return null;
  return _ImageDimensions(decoded.width, decoded.height);
}

_ImageProcessResult? _processImageTask(_ImageProcessRequest req) {
  img.Image? processed = img.decodeImage(req.sourceBytes);
  if (processed == null) return null;

  // 1. Rotation
  if (req.rotationDegrees == 90 ||
      req.rotationDegrees == 180 ||
      req.rotationDegrees == 270) {
    processed = img.copyRotate(processed, angle: req.rotationDegrees);
  }

  // 2. Crop
  final origW = processed.width;
  final origH = processed.height;

  final x = (origW * req.cropLeft).round().clamp(0, origW - 1);
  final y = (origH * req.cropTop).round().clamp(0, origH - 1);
  final w = (origW * (1.0 - req.cropLeft - req.cropRight))
      .round()
      .clamp(10, origW - x);
  final h = (origH * (1.0 - req.cropTop - req.cropBottom))
      .round()
      .clamp(10, origH - y);

  processed = img.copyCrop(processed, x: x, y: y, width: w, height: h);

  // 3. Scale / Resize
  int targetW = processed.width;
  if (req.targetMaxWebWidth != null &&
      processed.width > req.targetMaxWebWidth!) {
    targetW = req.targetMaxWebWidth!;
  }
  if (req.scaleFactor < 1.0) {
    targetW = (targetW * req.scaleFactor).round().clamp(20, targetW);
  }

  if (targetW < processed.width) {
    processed = img.copyResize(processed, width: targetW);
  }

  final outWidth = processed.width;
  final outHeight = processed.height;

  Uint8List resultBytes;
  if (req.isFinalSave) {
    resultBytes = req.encodeAsJpeg
        ? Uint8List.fromList(img.encodeJpg(processed, quality: 85))
        : Uint8List.fromList(img.encodePng(processed));
  } else {
    img.Image previewImg = processed;
    if (previewImg.width > 800) {
      previewImg = img.copyResize(previewImg, width: 800);
    }
    resultBytes = Uint8List.fromList(img.encodeJpg(previewImg, quality: 80));
  }

  return _ImageProcessResult(
    bytes: resultBytes,
    width: outWidth,
    height: outHeight,
  );
}

class ImageCropDialog extends StatefulWidget {
  final String imageSource;

  const ImageCropDialog({super.key, required this.imageSource});

  static Future<String?> show(BuildContext context, String imageSource) {
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (context) => ImageCropDialog(imageSource: imageSource),
    );
  }

  @override
  State<ImageCropDialog> createState() => _ImageCropDialogState();
}

class _ImageCropDialogState extends State<ImageCropDialog> {
  bool _isLoading = true;
  bool _isSaving = false;
  String? _errorMessage;

  Uint8List? _originalBytes;
  int _originalWidth = 0;
  int _originalHeight = 0;
  int? _previewWidth;
  int? _previewHeight;
  Uint8List? _previewBytes;
  int _updateSequence = 0;

  // Crop percentage controls (0.0 to 0.4 max crop per side)
  double _cropLeft = 0.0;
  double _cropRight = 0.0;
  double _cropTop = 0.0;
  double _cropBottom = 0.0;

  // Rotation in degrees (0, 90, 180, 270)
  int _rotationDegrees = 0;

  // Target width scale factor (0.2 to 1.0)
  double _scaleFactor = 1.0;

  // Web max width preset in pixels (null for original, 1200, 800, 450)
  int? _targetMaxWebWidth = 800; // Standardmäßig auf Web-800px vorgegeben für optimale Web-Performance

  // Selected aspect ratio preset
  String _aspectRatio = 'free'; // 'free', '1:1', '4:3', '16:9'

  Timer? _debounceTimer;

  @override
  void initState() {
    super.initState();
    _loadImage();
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadImage() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      Uint8List? bytes;
      final src = widget.imageSource;

      if (src.startsWith('data:image/')) {
        final cleanSource = src.contains('base64,') ? src.split('base64,')[1] : src;
        bytes = base64.decode(cleanSource);
      } else if (src.startsWith('http://') || src.startsWith('https://') || src.startsWith('blob:')) {
        final res = await http.get(Uri.parse(src));
        if (res.statusCode == 200) {
          bytes = res.bodyBytes;
        }
      } else if (!kIsWeb) {
        final file = File(src);
        if (await file.exists()) {
          bytes = await file.readAsBytes();
        }
      }

      if (bytes == null || bytes.isEmpty) {
        throw Exception('Bilddaten konnten nicht geladen werden.');
      }

      final dims = await compute(_decodeDimensionsTask, bytes);
      if (dims == null) {
        throw Exception('Bild konnte nicht dekodiert werden.');
      }

      _originalBytes = bytes;
      _originalWidth = dims.width;
      _originalHeight = dims.height;
      await _updatePreview();
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  void _schedulePreviewUpdate() {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 60), () {
      _updatePreview();
    });
  }

  void _applyAspectRatio(String ratio) {
    final isQuarterTurn = _rotationDegrees == 90 || _rotationDegrees == 270;
    final effW = (isQuarterTurn ? _originalHeight : _originalWidth).toDouble();
    final effH = (isQuarterTurn ? _originalWidth : _originalHeight).toDouble();

    double leftRight = 0.0;
    double topBottom = 0.0;

    if (ratio != 'free' && effW > 0 && effH > 0) {
      final double targetRatio = switch (ratio) {
        '1:1' => 1.0,
        '4:3' => 4.0 / 3.0,
        '16:9' => 16.0 / 9.0,
        _ => effW / effH,
      };
      final currentRatio = effW / effH;
      if (currentRatio > targetRatio) {
        leftRight = ((1.0 - (targetRatio / currentRatio)) / 2.0).clamp(0.0, 0.4);
      } else if (currentRatio < targetRatio) {
        topBottom = ((1.0 - (currentRatio / targetRatio)) / 2.0).clamp(0.0, 0.4);
      }
    }

    setState(() {
      _aspectRatio = ratio;
      _cropLeft = leftRight;
      _cropRight = leftRight;
      _cropTop = topBottom;
      _cropBottom = topBottom;
    });
    _schedulePreviewUpdate();
  }

  void _rotate90() {
    setState(() {
      _rotationDegrees = (_rotationDegrees + 90) % 360;
    });
    if (_aspectRatio != 'free') {
      _applyAspectRatio(_aspectRatio);
    } else {
      _schedulePreviewUpdate();
    }
  }

  Future<void> _updatePreview() async {
    if (_originalBytes == null) return;
    final seq = ++_updateSequence;

    final result = await compute(
      _processImageTask,
      _ImageProcessRequest(
        sourceBytes: _originalBytes!,
        rotationDegrees: _rotationDegrees,
        cropLeft: _cropLeft,
        cropRight: _cropRight,
        cropTop: _cropTop,
        cropBottom: _cropBottom,
        targetMaxWebWidth: _targetMaxWebWidth,
        scaleFactor: _scaleFactor,
        isFinalSave: false,
      ),
    );

    if (!mounted || seq != _updateSequence || result == null) return;
    setState(() {
      _previewWidth = result.width;
      _previewHeight = result.height;
      _previewBytes = result.bytes;
      _isLoading = false;
    });
  }

  Future<void> _onSave() async {
    _debounceTimer?.cancel();
    if (_originalBytes == null) return;

    setState(() {
      _isSaving = true;
    });

    try {
      final result = await compute(
        _processImageTask,
        _ImageProcessRequest(
          sourceBytes: _originalBytes!,
          rotationDegrees: _rotationDegrees,
          cropLeft: _cropLeft,
          cropRight: _cropRight,
          cropTop: _cropTop,
          cropBottom: _cropBottom,
          targetMaxWebWidth: _targetMaxWebWidth,
          scaleFactor: _scaleFactor,
          isFinalSave: true,
          encodeAsJpeg: kIsWeb,
        ),
      );

      if (result == null) {
        throw Exception('Bild konnte nicht verarbeitet werden.');
      }

      String savedTarget;
      if (kIsWeb) {
        savedTarget = 'data:image/jpeg;base64,${base64Encode(result.bytes)}';
      } else {
        final appDir = await getApplicationDocumentsDirectory();
        final fileName = 'cropped_${DateTime.now().millisecondsSinceEpoch}.png';
        final outFile = File('${appDir.path}/$fileName');
        await outFile.writeAsBytes(result.bytes);
        savedTarget = outFile.path;
      }

      if (mounted) {
        Navigator.pop(context, savedTarget);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isSaving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Container(
        width: 580,
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.9,
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(Icons.crop, color: Colors.amber),
                    SizedBox(width: 8),
                    Text(
                      'Bild zuschneiden & skalieren',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const Divider(),

            // Content Body
            Expanded(
              child: _isLoading || _isSaving
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(),
                          const SizedBox(height: 12),
                          Text(_isSaving ? 'Bild wird optimiert...' : 'Bild wird geladen...'),
                        ],
                      ),
                    )
                  : _errorMessage != null
                      ? Center(
                          child: Text(
                            'Fehler: $_errorMessage',
                            style: const TextStyle(color: Colors.red),
                          ),
                        )
                      : SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // Live Image Preview Container
                              Container(
                                height: 260,
                                decoration: BoxDecoration(
                                  color: Colors.black12,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: Colors.amber.withValues(alpha: 0.4)),
                                ),
                                child: Center(
                                  child: _previewBytes != null
                                      ? Image.memory(
                                          _previewBytes!,
                                          fit: BoxFit.contain,
                                        )
                                      : const Icon(Icons.image, size: 64, color: Colors.grey),
                                ),
                              ),
                              const SizedBox(height: 16),

                              // Format / Ratio Buttons & Drehen
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text(
                                    'Seitenverhältnis:',
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: _rotate90,
                                    icon: const Icon(Icons.rotate_right, size: 18),
                                    label: const Text('90° Drehen'),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                children: [
                                  ChoiceChip(
                                    label: const Text('Frei'),
                                    selected: _aspectRatio == 'free',
                                    onSelected: (_) => _applyAspectRatio('free'),
                                  ),
                                  ChoiceChip(
                                    label: const Text('1:1 (Quadrat)'),
                                    selected: _aspectRatio == '1:1',
                                    onSelected: (_) => _applyAspectRatio('1:1'),
                                  ),
                                  ChoiceChip(
                                    label: const Text('4:3'),
                                    selected: _aspectRatio == '4:3',
                                    onSelected: (_) => _applyAspectRatio('4:3'),
                                  ),
                                  ChoiceChip(
                                    label: const Text('16:9 (Breitbild)'),
                                    selected: _aspectRatio == '16:9',
                                    onSelected: (_) => _applyAspectRatio('16:9'),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),

                              // Crop Sliders
                              const Text(
                                'Ränder zuschneiden:',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                              ),
                              Row(
                                children: [
                                  const SizedBox(width: 60, child: Text('Horizontal:')),
                                  Expanded(
                                    child: Slider(
                                      value: _cropLeft,
                                      min: 0.0,
                                      max: 0.4,
                                      activeColor: Colors.amber,
                                      onChanged: (v) {
                                        setState(() {
                                          _cropLeft = v;
                                          _cropRight = v;
                                        });
                                        _schedulePreviewUpdate();
                                      },
                                    ),
                                  ),
                                  Text('${(_cropLeft * 200).toStringAsFixed(0)}%'),
                                ],
                              ),
                              Row(
                                children: [
                                  const SizedBox(width: 60, child: Text('Vertikal:')),
                                  Expanded(
                                    child: Slider(
                                      value: _cropTop,
                                      min: 0.0,
                                      max: 0.4,
                                      activeColor: Colors.amber,
                                      onChanged: (v) {
                                        setState(() {
                                          _cropTop = v;
                                          _cropBottom = v;
                                        });
                                        _schedulePreviewUpdate();
                                      },
                                    ),
                                  ),
                                  Text('${(_cropTop * 200).toStringAsFixed(0)}%'),
                                ],
                              ),
                              const SizedBox(height: 16),

                              // Web Preset Size Selection & Resize / Scale Slider
                              const Text(
                                'Web-Größe & Skalierung:',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  ChoiceChip(
                                    label: const Text('Original'),
                                    selected: _targetMaxWebWidth == null,
                                    onSelected: (_) {
                                      setState(() {
                                        _targetMaxWebWidth = null;
                                      });
                                      _schedulePreviewUpdate();
                                    },
                                  ),
                                  ChoiceChip(
                                    label: const Text('Web Groß (1200px)'),
                                    selected: _targetMaxWebWidth == 1200,
                                    onSelected: (_) {
                                      setState(() {
                                        _targetMaxWebWidth = 1200;
                                      });
                                      _schedulePreviewUpdate();
                                    },
                                  ),
                                  ChoiceChip(
                                    label: const Text('Web Standard (800px)'),
                                    selected: _targetMaxWebWidth == 800,
                                    onSelected: (_) {
                                      setState(() {
                                        _targetMaxWebWidth = 800;
                                      });
                                      _schedulePreviewUpdate();
                                    },
                                  ),
                                  ChoiceChip(
                                    label: const Text('Kompakt (450px)'),
                                    selected: _targetMaxWebWidth == 450,
                                    onSelected: (_) {
                                      setState(() {
                                        _targetMaxWebWidth = 450;
                                      });
                                      _schedulePreviewUpdate();
                                    },
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  const Icon(Icons.photo_size_select_large, size: 20, color: Colors.grey),
                                  Expanded(
                                    child: Slider(
                                      value: _scaleFactor,
                                      min: 0.2,
                                      max: 1.0,
                                      activeColor: Colors.amber,
                                      onChanged: (v) {
                                        setState(() {
                                          _scaleFactor = v;
                                        });
                                        _schedulePreviewUpdate();
                                      },
                                    ),
                                  ),
                                  Text('${(_scaleFactor * 100).toStringAsFixed(0)}%'),
                                ],
                              ),
                              if (_previewWidth != null && _previewHeight != null)
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: Colors.amber.withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      'Ziel-Auflösung: $_previewWidth x $_previewHeight px',
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
            ),
            const SizedBox(height: 12),

            // Footer Actions
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Abbrechen'),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.amber,
                    foregroundColor: Colors.black,
                  ),
                  onPressed: _previewBytes != null && !_isSaving ? _onSave : null,
                  icon: const Icon(Icons.check),
                  label: const Text('Übernehmen & Speichern', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
