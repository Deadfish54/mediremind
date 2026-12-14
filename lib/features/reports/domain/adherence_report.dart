import '../../medications/domain/dose_log.dart';
import '../../medications/domain/medication.dart';
import '../../medications/domain/schedule_logic.dart';

/// How many doses were taken, skipped and missed. Doses that are not due
/// yet are [pending] and do not count for or against anyone.
class DoseCount {
  const DoseCount({this.taken = 0, this.skipped = 0, this.missed = 0, this.pending = 0});

  final int taken;
  final int skipped;
  final int missed;
  final int pending;

  /// Doses whose time has come, one way or the other.
  int get due => taken + skipped + missed;

  /// Whole percent of due doses taken, or null when none were due. Never
  /// rounds up to 100 while a dose is missing.
  int? get percent => due == 0 ? null : (taken * 100 / due).floor();

  DoseCount operator +(DoseCount o) => DoseCount(
        taken: taken + o.taken,
        skipped: skipped + o.skipped,
        missed: missed + o.missed,
        pending: pending + o.pending,
      );
}

class DayReport {
  const DayReport(this.date, this.count);
  final DateTime date;
  final DoseCount count;
}

class MedicineReport {
  const MedicineReport(this.medication, this.count);
  final Medication medication;
  final DoseCount count;
}

class MissedDose {
  const MissedDose(this.medication, this.scheduledAt);
  final Medication medication;
  final DateTime scheduledAt;
}

/// What happened over the last days, worked out from the schedule and the
/// saved dose logs. Pure logic, so it is easy to unit test.
class AdherenceReport {
  const AdherenceReport({
    required this.total,
    required this.days,
    required this.medicines,
    required this.missed,
  });

  final DoseCount total;

  /// Oldest first, today last; one entry per day.
  final List<DayReport> days;

  /// Medicines with doses due in this time, the most missed first.
  final List<MedicineReport> medicines;

  /// Missed doses, newest first.
  final List<MissedDose> missed;

  /// Days in a row, up to now, with every dose taken. Days without doses
  /// neither count nor break it, and today only counts once it is complete.
  int get streak {
    var n = 0;
    for (final day in days.reversed) {
      final c = day.count;
      if (c.missed + c.skipped > 0) break;
      if (c.taken > 0 && c.pending == 0) n++;
    }
    return n;
  }

  /// Reports on the [dayCount] days up to and including [now]'s.
  /// [meds] should include stopped medicines.
  factory AdherenceReport.build({
    required List<Medication> meds,
    required List<DoseLog> logs,
    required DateTime now,
    required int dayCount,
  }) {
    final byId = {for (final m in meds) m.id: m};
    final logsByDay = <DateTime, Map<String, DoseLog>>{};
    for (final log in logs) {
      final at = log.scheduledAt;
      (logsByDay[DateTime(at.year, at.month, at.day)] ??= {})[log.id] = log;
    }

    var total = const DoseCount();
    final days = <DayReport>[];
    final perMed = <String, DoseCount>{};
    final missed = <MissedDose>[];

    for (var back = dayCount - 1; back >= 0; back--) {
      final date = DateTime(now.year, now.month, now.day - back);
      // Expected doses, overridden by what was saved. Saved logs for times
      // that are no longer in the schedule still count.
      final doses = {
        for (final m in meds)
          for (final d in ScheduleLogic.expectedDoses(m, date)) d.id: d,
        ...?logsByDay[date],
      };

      var day = const DoseCount();
      for (final dose in doses.values) {
        final one = switch (dose.status) {
          DoseStatus.taken => const DoseCount(taken: 1),
          DoseStatus.skipped => const DoseCount(skipped: 1),
          _ when ScheduleLogic.isMissed(dose, now) => const DoseCount(missed: 1),
          _ => const DoseCount(pending: 1),
        };
        day += one;
        perMed[dose.medId] = (perMed[dose.medId] ?? const DoseCount()) + one;
        final med = byId[dose.medId];
        if (one.missed > 0 && med != null) missed.add(MissedDose(med, dose.scheduledAt));
      }
      days.add(DayReport(date, day));
      total += day;
    }

    missed.sort((a, b) => b.scheduledAt.compareTo(a.scheduledAt));
    final medicines = [
      for (final MapEntry(:key, :value) in perMed.entries)
        if (value.due > 0 && byId[key] != null) MedicineReport(byId[key]!, value),
    ]..sort((a, b) {
        final byPercent = a.count.percent!.compareTo(b.count.percent!);
        return byPercent != 0 ? byPercent : a.medication.name.compareTo(b.medication.name);
      });

    return AdherenceReport(total: total, days: days, medicines: medicines, missed: missed);
  }
}
