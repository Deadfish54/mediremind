import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Opens the phone's share sheet (WhatsApp, email, SMS...) with some text.
/// Android side: android/.../ShareChannel.kt.
class ReportSharer {
  const ReportSharer();

  static const channel = MethodChannel('mediremind/share');

  /// False where the share sheet cannot be shown; copy the text instead.
  Future<bool> share({required String subject, required String text}) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return false;
    return await channel.invokeMethod<bool>('shareText', {'subject': subject, 'text': text}) ?? false;
  }

  Future<void> copy(String text) => Clipboard.setData(ClipboardData(text: text));
}
