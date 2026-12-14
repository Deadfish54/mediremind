import 'package:flutter_test/flutter_test.dart';
import 'package:mediremind/features/medications/domain/dose_log.dart';
import 'package:mediremind/features/medications/domain/medication.dart';
import 'package:mediremind/features/reports/domain/adherence_report.dart';

Medication med(
  String id, {
  List<DoseTime> times = const [DoseTime(8, 0)],
  DateTime? start,
  DateTime? end,
  bool active = true,
  DateTime? since,
  DateTime? stopped,
}) =>
    Medication(
      id: id,
      name: 'Med $id',
      strength: '',
      form: MedicineForm.tablet,
      times: times,
      startDate: start ?? DateTime(2026, 11, 1),
      endDate: end,
      active: active,
      scheduleSince: since,
      stoppedAt: stopped,
    );

DoseLog log(String medId, DateTime at, DoseStatus status) =>
    DoseLog(id: DoseLog.idFor(medId, at), medId: medId, scheduledAt: at, status: status);

void main() {
  final now = DateTime(2026, 12, 2, 12, 0);
  DateTime day(int d, [int h = 8]) => DateTime(2026, 12, d, h);

  AdherenceReport build(List<Medication> meds, [List<DoseLog> logs = const [], int days = 3]) =>
      AdherenceReport.build(meds: meds, logs: logs, now: now, dayCount: days);

  test('counts taken, skipped and missed, and leaves out doses not due yet', () {
    final r = build([
      med('a', times: const [DoseTime(8, 0), DoseTime(20, 0)]),
    ], [
      log('a', DateTime(2026, 11, 30, 8), DoseStatus.taken),
      log('a', DateTime(2026, 11, 30, 20), DoseStatus.skipped),
      log('a', day(1), DoseStatus.taken),
      log('a', day(2), DoseStatus.taken),
    ]);
    expect(r.days.map((d) => d.date), [DateTime(2026, 11, 30), DateTime(2026, 12, 1), DateTime(2026, 12, 2)]);
    expect((r.total.taken, r.total.skipped, r.total.missed, r.total.pending), (3, 1, 1, 1));
    expect(r.total.percent, 60);
    expect(r.missed.single.scheduledAt, day(1, 20));
  });

  test('a dose within the 30 minutes of grace is not missed yet', () {
    final r = build([med('a', times: const [DoseTime(11, 45)], since: day(2, 9))], const [], 1);
    expect((r.total.missed, r.total.pending), (0, 1));
    expect(r.total.percent, isNull);
  });

  test('an undone dose (saved as pending) counts as missed once it is late', () {
    final r = build([med('a')], [log('a', day(1), DoseStatus.pending)], 2);
    expect(r.total.missed, 2);
  });

  test('never rounds up to 100 percent', () {
    expect(const DoseCount(taken: 299, missed: 1).percent, 99);
    expect(const DoseCount(taken: 3).percent, 100);
  });

  test('changing the times does not rewrite the past', () {
    final r = build([
      // Moved from 8:00 to 9:00 this morning.
      med('a', times: const [DoseTime(9, 0)], since: day(2, 8)),
    ], [
      log('a', DateTime(2026, 11, 30, 8), DoseStatus.taken),
      log('a', day(1), DoseStatus.taken),
      log('a', day(2, 9), DoseStatus.taken),
    ]);
    expect((r.total.taken, r.total.missed), (3, 0));
  });

  test('a medicine added today with an earlier time is not missed', () {
    expect(build([med('a', start: day(2, 0), since: day(2, 11))]).total.due, 0);
  });

  test('a stopped medicine keeps its history up to when it was stopped', () {
    final r = build([med('a', active: false, stopped: day(1, 12))], [
      log('a', DateTime(2026, 11, 30, 8), DoseStatus.taken),
    ]);
    expect((r.total.taken, r.total.missed), (1, 1)); // 30 Nov taken, 1 Dec missed, 2 Dec not expected
  });

  test('a medicine stopped before stop times were recorded only counts its logs', () {
    final r = build([med('a', active: false)], [log('a', day(1), DoseStatus.taken)]);
    expect((r.total.taken, r.total.missed), (1, 0));
  });

  test('respects start and end dates', () {
    expect(build([med('a', start: day(3, 0))]).total.due, 0);
    expect(build([med('a', end: DateTime(2026, 11, 30))]).total.missed, 1);
  });

  test('logs outside the days are ignored', () {
    final r = build([med('a', since: day(2, 0))], [log('a', DateTime(2026, 11, 20, 8), DoseStatus.taken)]);
    expect(r.total.taken, 0);
  });

  test('medicines are listed with the lowest first', () {
    final r = build([med('a'), med('b')], [
      for (final d in [DateTime(2026, 11, 30, 8), day(1), day(2)]) log('a', d, DoseStatus.taken),
      log('b', day(1), DoseStatus.taken),
    ]);
    expect(r.medicines.map((m) => (m.medication.id, m.count.percent)), [('b', 33), ('a', 100)]);
  });

  group('streak', () {
    List<DoseLog> taken(List<DateTime> at) => [for (final d in at) log('a', d, DoseStatus.taken)];

    test('counts full days up to now', () {
      final r = build([med('a')], taken([DateTime(2026, 11, 30, 8), day(1), day(2)]));
      expect(r.streak, 3);
    });

    test('today does not break it while doses are still to come', () {
      final r = build(
        [med('a', times: const [DoseTime(20, 0)])],
        taken([DateTime(2026, 11, 30, 20), day(1, 20)]),
      );
      expect(r.streak, 2);
    });

    test('a missed or skipped dose ends it', () {
      expect(build([med('a')], taken([DateTime(2026, 11, 30, 8), day(2)])).streak, 1);
      final skipped = [...taken([DateTime(2026, 11, 30, 8), day(1)]), log('a', day(2), DoseStatus.skipped)];
      expect(build([med('a')], skipped).streak, 0);
    });

    test('days without doses neither count nor end it', () {
      final r = build([med('a', end: DateTime(2026, 11, 30))], taken([DateTime(2026, 11, 30, 8)]));
      expect(r.streak, 1);
    });
  });
}
