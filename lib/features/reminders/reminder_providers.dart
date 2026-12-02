import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_providers.dart';
import '../medications/domain/dose_log.dart';
import '../medications/medication_providers.dart';
import 'data/reminder_service.dart';
import 'data/voice_reminder_scheduler.dart';

final voiceReminderSchedulerProvider = Provider<VoiceReminderScheduler>(
  (ref) => const VoiceReminderScheduler(),
);

final reminderServiceProvider = Provider<ReminderService>(
  (ref) => ReminderService(
    FlutterLocalNotificationsPlugin(),
    ref.watch(voiceReminderSchedulerProvider),
  ),
);

/// Keeps scheduled reminders in step with the data. It re-plans whenever
/// the medicine list or today's log changes (so also at midnight, when the
/// day's log stream switches), and clears everything on sign-out. Watched
/// once at the app root; invalidate it to force a re-plan (e.g. on resume).
final reminderSyncProvider = Provider<void>((ref) {
  final service = ref.watch(reminderServiceProvider);
  final auth = ref.watch(authStateProvider);
  if (auth.hasValue && auth.value == null) {
    service.clear();
    return;
  }
  final meds = ref.watch(medicationsProvider).valueOrNull;
  if (meds == null) return; // still loading: keep what is already scheduled
  final logs = ref.watch(todayLogsProvider).valueOrNull ?? const <DoseLog>[];
  final handled = {
    for (final l in logs)
      if (l.status != DoseStatus.pending) l.id,
  };
  service.sync(meds, handled: handled);
});

/// Whether notifications are allowed. Re-checked when the app resumes.
final remindersEnabledProvider = FutureProvider<bool>(
  (ref) => ref.watch(reminderServiceProvider).areEnabled(),
);

/// Whether reminders can ring at the exact minute. Re-checked on resume.
final remindersOnTimeProvider = FutureProvider<bool>(
  (ref) => ref.watch(reminderServiceProvider).canRingOnTime(),
);

/// Whether Medi speaks before each dose (the switch in the account sheet).
final voiceRemindersEnabledProvider =
    AsyncNotifierProvider<VoiceRemindersEnabled, bool>(VoiceRemindersEnabled.new);

class VoiceRemindersEnabled extends AsyncNotifier<bool> {
  @override
  Future<bool> build() => ref.watch(voiceReminderSchedulerProvider).isEnabled();

  /// Flips the switch at once, and back again if it could not be saved.
  Future<void> set(bool enabled) async {
    final before = state;
    state = AsyncData(enabled);
    try {
      await ref.read(voiceReminderSchedulerProvider).setEnabled(enabled);
    } catch (e, st) {
      debugPrint('Reminders: could not change voice reminders: $e\n$st');
      state = before;
    }
  }
}
