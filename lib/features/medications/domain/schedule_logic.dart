import 'dart:math' as math;

import 'dose_log.dart';
import 'medication.dart';

/// Pure business logic — no Flutter, no Firebase — so it is easy to unit test.
class ScheduleLogic {
  ScheduleLogic._();

  /// How long after the scheduled time a dose counts as missed (proposal: 30 min).
  static const missedAfter = Duration(minutes: 30);

  /// Is [med] scheduled on [day]? Compares calendar dates only.
  static bool isActiveOn(Medication med, DateTime day) {
    if (!med.active) return false;
    final d = _dateOnly(day);
    if (d.isBefore(_dateOnly(med.startDate))) return false;
    if (med.endDate != null && d.isAfter(_dateOnly(med.endDate!))) return false;
    return true;
  }

  /// All doses due on [day] across [meds], sorted by time, as pending logs.
  static List<DoseLog> dosesForDay(List<Medication> meds, DateTime day) {
    final doses = <DoseLog>[
      for (final med in meds)
        if (isActiveOn(med, day))
          for (final t in med.times)
            DoseLog(
              id: DoseLog.idFor(med.id, t.onDate(day)),
              medId: med.id,
              scheduledAt: t.onDate(day),
            ),
    ];
    doses.sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
    return doses;
  }

  /// The doses of [med] that were really expected on [day], for reports:
  /// only while its current times applied and before it was stopped.
  static List<DoseLog> expectedDoses(Medication med, DateTime day) {
    final d = _dateOnly(day);
    if (d.isBefore(_dateOnly(med.startDate))) return const [];
    if (med.endDate != null && d.isAfter(_dateOnly(med.endDate!))) return const [];
    final until = med.stoppedAt;
    if (!med.active && until == null) return const []; // no idea when it stopped
    return [
      for (final t in med.times)
        if (!t.onDate(d).isBefore(med.scheduleSince ?? med.startDate) &&
            (med.active || t.onDate(d).isBefore(until!)))
          DoseLog(id: DoseLog.idFor(med.id, t.onDate(d)), medId: med.id, scheduledAt: t.onDate(d)),
    ];
  }

  /// A pending dose becomes missed once [missedAfter] has passed.
  static bool isMissed(DoseLog log, DateTime now) {
    if (log.status != DoseStatus.pending) return log.status == DoseStatus.missed;
    return !now.isBefore(log.scheduledAt.add(missedAfter));
  }

  /// Percentage (0–100) of doses taken, ignoring ones still pending in time.
  /// Skipped doses count against adherence.
  static double adherencePercent(List<DoseLog> logs, DateTime now) {
    var due = 0;
    var taken = 0;
    for (final log in logs) {
      if (log.status == DoseStatus.pending && !isMissed(log, now)) continue;
      due++;
      if (log.status == DoseStatus.taken) taken++;
    }
    if (due == 0) return 100;
    return taken * 100 / due;
  }

  /// Whole days of medicine left, given stock and daily use.
  static int daysOfStockLeft(Medication med) {
    final perDay = med.dosesPerDay * med.unitsPerDose;
    if (perDay == 0) return 0;
    return med.stockCount ~/ perDay;
  }

  /// Proposal: warn when stock drops below 5 days.
  static const refillThresholdDays = 5;

  static bool needsRefill(Medication med, {int thresholdDays = refillThresholdDays}) =>
      daysOfStockLeft(med) < thresholdDays;

  /// Stock after a dose is taken; never goes below zero.
  static int stockAfterDose(Medication med) =>
      math.max(0, med.stockCount - med.unitsPerDose);

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
}
