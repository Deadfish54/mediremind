import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../domain/reminder_planner.dart';
import '../domain/voice_message.dart';

/// The user's choices about voice reminders, saved on this phone.
class VoiceSettings {
  const VoiceSettings({required this.enabled, required this.language});

  final bool enabled;
  final VoiceLanguage language;

  VoiceSettings copyWith({bool? enabled, VoiceLanguage? language}) =>
      VoiceSettings(enabled: enabled ?? this.enabled, language: language ?? this.language);
}

/// How playing a sample went.
enum VoiceOutcome {
  spoken,

  /// The phone has no Bangla voice (English was used where possible).
  languageMissing,

  /// The phone cannot speak at all.
  failed,

  /// Another sample was started, or the app was closed.
  interrupted,
}

/// Hands the plan of voice reminders to Android, which speaks them even
/// when the app is closed (see android/.../voice/VoiceReminderChannel.kt).
/// Other platforms cannot speak from the background, so nothing happens there.
class VoiceReminderScheduler {
  const VoiceReminderScheduler();

  static const channel = MethodChannel('mediremind/voice_reminders');

  bool get isSupported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// On unless turned off; Bangla by default on a phone set to Bangla.
  Future<VoiceSettings> settings() async {
    final saved = isSupported ? await channel.invokeMapMethod<String, Object?>('settings') : null;
    return VoiceSettings(
      enabled: saved?['enabled'] as bool? ?? false,
      language: VoiceLanguage.fromCode(saved?['language'] as String?),
    );
  }

  /// The plan is kept, so turning it back on needs no re-plan.
  Future<void> setEnabled(bool enabled) async {
    if (!isSupported) return;
    await channel.invokeMethod<void>('setEnabled', enabled);
  }

  /// The plan holds both languages, so this needs no re-plan either.
  Future<void> setLanguage(VoiceLanguage language) async {
    if (!isSupported) return;
    await channel.invokeMethod<void>('setLanguage', language.code);
  }

  /// Speaks a short greeting now; completes when it has been said.
  Future<VoiceOutcome> playSample(VoiceLanguage language) async {
    if (!isSupported) return VoiceOutcome.failed;
    final outcome = await channel.invokeMethod<String>('playSample', {
      'language': language.code,
      'english': VoiceMessage.sampleEnglish,
      'bangla': VoiceMessage.sampleBangla,
    });
    return switch (outcome) {
      'SPOKEN' => VoiceOutcome.spoken,
      'LANGUAGE_MISSING' => VoiceOutcome.languageMissing,
      'FAILED' => VoiceOutcome.failed,
      _ => VoiceOutcome.interrupted,
    };
  }

  /// Opens the phone's voice downloads, where Bangla can be installed.
  Future<void> installVoices() async {
    if (!isSupported) return;
    await channel.invokeMethod<void>('installVoices');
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
            'english': VoiceMessage.english(p),
            'bangla': VoiceMessage.bangla(p),
          },
    ]);
  }
}
