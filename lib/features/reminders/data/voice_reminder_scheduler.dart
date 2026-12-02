import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../domain/reminder_planner.dart';
import '../domain/voice_message.dart';

/// Hands the plan of voice reminders to Android, which speaks them even
/// when the app is closed (see android/.../voice/VoiceReminders.kt).
/// Other platforms cannot speak from the background, so nothing happens there.
class VoiceReminderScheduler {
  const VoiceReminderScheduler();

  static const channel = MethodChannel('mediremind/voice_reminders');

  bool get isSupported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Whether the user wants voice reminders (on unless turned off).
  Future<bool> isEnabled() async {
    if (!isSupported) return false;
    return await channel.invokeMethod<bool>('isEnabled') ?? true;
  }

  /// Saved on the phone. The plan is kept, so turning it back on needs no re-plan.
  Future<void> setEnabled(bool enabled) async {
    if (!isSupported) return;
    await channel.invokeMethod<void>('setEnabled', enabled);
  }

  /// Replaces all voice reminders with one for each of [plans] whose
  /// heads-up time is still ahead of [now].
  Future<void> replaceAll(List<PlannedReminder> plans, DateTime now) async {
    if (!isSupported) return;
    await channel.invokeMethod<void>('replaceAll', [
      for (final p in plans)
        if (p.voiceAt.isAfter(now))
          {
            'at': p.voiceAt.millisecondsSinceEpoch,
            'doseAt': p.at.millisecondsSinceEpoch,
            'title': VoiceMessage.title(p),
            'body': VoiceMessage.body(p),
            'speech': VoiceMessage.speech(p),
          },
    ]);
  }
}
