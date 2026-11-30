import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_providers.dart';
import '../medications/domain/dose_log.dart';
import '../medications/medication_providers.dart';
import 'data/reminder_service.dart';

final reminderServiceProvider = Provider<ReminderService>(
  (ref) => ReminderService(FlutterLocalNotificationsPlugin()),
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
