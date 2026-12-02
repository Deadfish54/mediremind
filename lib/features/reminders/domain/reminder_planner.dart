import '../../medications/domain/medication.dart';
import '../../medications/domain/schedule_logic.dart';

/// One notification to schedule: every medicine due at the same minute,
/// grouped so an elderly user gets one clear alert instead of several.
class PlannedReminder {
  const PlannedReminder({required this.id, required this.at, required this.medications});

  /// Notification id, unique within one plan.
  final int id;

  /// Local wall-clock time of the dose.
  final DateTime at;

  /// When Medi speaks about it: [ReminderPlanner.voiceLead] before [at].
  DateTime get voiceAt => at.subtract(ReminderPlanner.voiceLead);

  final List<Medication> medications;
}

/// Pure planning logic (no plugin, no Firebase) so it is easy to unit test.
class ReminderPlanner {
  ReminderPlanner._();

  /// How long before a dose the voice reminder speaks.
  static const voiceLead = Duration(minutes: 5);

  /// Android allows at most 500 scheduled alarms per app; stay well below.
  static const maxReminders = 400;

  /// How far ahead to schedule. The plan is rebuilt whenever medicines or
  /// today's log change, so this only matters if the app is not opened
  /// for a long time.
  static const maxDays = 14;

  /// Every upcoming dose time from [now], grouped by minute, for as many
  /// days as fit in [maxReminders] (at most [maxDays]). Doses whose log id
  /// is in [handled] (already taken or skipped) are left out.
  static List<PlannedReminder> plan(
    List<Medication> meds,
    DateTime now, {
    Set<String> handled = const {},
  }) {
    final active = meds.where((m) => m.active).toList();
    final perDay = active.fold<int>(0, (n, m) => n + m.times.length);
    if (perDay == 0) return const [];

    final byId = {for (final m in active) m.id: m};
    final days = (maxReminders ~/ perDay).clamp(1, maxDays);
    final plans = <PlannedReminder>[];

    for (var d = 0; d < days; d++) {
      final day = DateTime(now.year, now.month, now.day + d);
      // dosesForDay is sorted by time, so equal times are adjacent.
      DateTime? slot;
      var group = <Medication>[];

      void flush() {
        if (slot != null && group.isNotEmpty) {
          plans.add(PlannedReminder(id: plans.length + 1, at: slot, medications: group));
        }
      }

      for (final dose in ScheduleLogic.dosesForDay(active, day)) {
        if (!dose.scheduledAt.isAfter(now) || handled.contains(dose.id)) continue;
        if (dose.scheduledAt != slot) {
          flush();
          if (plans.length >= maxReminders) return plans;
          slot = dose.scheduledAt;
          group = [];
        }
        group.add(byId[dose.medId]!);
      }
      flush();
      if (plans.length >= maxReminders) return plans.sublist(0, maxReminders);
    }
    return plans;
  }
}
