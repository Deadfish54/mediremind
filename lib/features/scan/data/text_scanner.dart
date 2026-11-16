import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../domain/medicine_text_parser.dart';

/// Reads printed text from a photo. Behind an interface so tests and the
/// UI never depend on ML Kit directly.
abstract class TextScanner {
  Future<List<OcrLine>> readLines(String imagePath);
}

/// Google ML Kit on-device text recognition (Latin script).
/// Works offline, nothing is uploaded.
class MlKitTextScanner implements TextScanner {
  @override
  Future<List<OcrLine>> readLines(String imagePath) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final result = await recognizer.processImage(InputImage.fromFilePath(imagePath));
      return [
        for (final block in result.blocks)
          for (final line in block.lines) OcrLine(line.text, line.boundingBox.height),
      ];
    } finally {
      await recognizer.close();
    }
  }
}

final textScannerProvider = Provider<TextScanner>((ref) => MlKitTextScanner());
