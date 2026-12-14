import 'dart:math' as math;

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

/// A notification that a medicine is running low.
class PlannedRefill {
  const PlannedRefill({required this.at, required this.medication, required this.daysLeft});

  final DateTime at;
  final Medication medication;

  /// Whole days of medicine left at [at], if the doses are taken as planned.
  final int daysLeft;

  String get title => medication.stockCount <= 0
      ? '${medication.name} is out of stock'
      : '${medication.name} is running low';

  String get body {
    const update = 'then update the stock in MediRemind.';
    if (medication.stockCount <= 0) return 'Buy more, $update';
    if (daysLeft == 0) return 'Less than a day left. Buy more today, $update';
    return 'About $daysLeft ${daysLeft == 1 ? 'day' : 'days'} left. Buy more soon, $update';
  }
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

  /// When refill reminders show: mid-morning, after the morning doses.
  static const refillHour = 10;

  /// Most refill reminders to set at once (one per medicine).
  static const maxRefills = 40;

  /// One reminder per medicine, on the morning its stock is first expected
  /// to drop below [ScheduleLogic.refillThresholdDays] days, assuming the
  /// doses are taken as planned. A medicine that is already low is reminded
  /// the next morning; the plan is rebuilt whenever the app is used, so that
  /// repeats daily until the stock is updated. Nothing is planned for a
  /// course that ends first.
  static List<PlannedRefill> planRefills(List<Medication> meds, DateTime now) {
    DateTime day(DateTime d, [int plus = 0]) => DateTime(d.year, d.month, d.day + plus);
    int daysBetween(DateTime a, DateTime b) =>
        DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

    final today = day(now);
    final refills = <PlannedRefill>[];
    for (final m in meds) {
      if (!m.active || m.dosesPerDay * m.unitsPerDose == 0) continue;
      final left = ScheduleLogic.daysOfStockLeft(m);
      // Stock only goes down once the medicine has started.
      final start = m.startDate.isAfter(today) ? day(m.startDate) : today;
      final lowFrom = day(start, math.max(0, left - (ScheduleLogic.refillThresholdDays - 1)));
      var at = DateTime(lowFrom.year, lowFrom.month, lowFrom.day, refillHour);
      if (!at.isAfter(now)) at = DateTime(today.year, today.month, today.day + 1, refillHour);
      if (m.endDate != null && day(at).isAfter(day(m.endDate!))) continue;
      refills.add(PlannedRefill(
        at: at,
        medication: m,
        daysLeft: math.max(0, left - math.max(0, daysBetween(start, at))),
      ));
      if (refills.length == maxRefills) break;
    }
    return refills;
  }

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
