import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/medicine_text_parser.dart';

/// Reads printed text from a photo. Behind an interface so tests and the
/// UI never depend on a specific OCR engine.
abstract class TextScanner {
  Future<List<OcrLine>> readLines(String imagePath);
}

/// On-device text recognition through each phone's own engine:
/// Google ML Kit on Android, Apple Vision on iPhone (see MainActivity.kt and
/// AppDelegate.swift). Works offline, nothing is uploaded.
///
/// Apple Vision is used on iOS because ML Kit has no build for Apple Silicon
/// iPhone simulators, which stopped the app from running there at all.
class NativeTextScanner implements TextScanner {
  static const _channel = MethodChannel('mediremind/ocr');

  @override
  Future<List<OcrLine>> readLines(String imagePath) async {
    final raw = await _channel.invokeListMethod<Object?>('readLines', {'path': imagePath});
    return [
      for (final item in raw ?? const <Object?>[])
        if (item is Map)
          OcrLine(
            (item['text'] as String?) ?? '',
            ((item['height'] as num?) ?? 0).toDouble(),
          ),
    ];
  }
}

final textScannerProvider = Provider<TextScanner>((ref) => NativeTextScanner());
