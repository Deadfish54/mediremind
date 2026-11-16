import 'package:flutter_test/flutter_test.dart';
import 'package:mediremind/features/medications/domain/dose_log.dart';
import 'package:mediremind/features/medications/domain/medication.dart';
import 'package:mediremind/features/medications/domain/schedule_logic.dart';

Medication med({
  String id = 'm1',
  List<DoseTime> times = const [DoseTime(8, 0), DoseTime(20, 0)],
  DateTime? start,
  DateTime? end,
  int stock = 20,
  int unitsPerDose = 1,
  bool active = true,
}) =>
    Medication(
      id: id,
      name: 'Napa',
      strength: '500 mg',
      form: MedicineForm.tablet,
      times: times,
      startDate: start ?? DateTime(2026, 11, 1),
      endDate: end,
      stockCount: stock,
      unitsPerDose: unitsPerDose,
      active: active,
    );

void main() {
  final day = DateTime(2026, 11, 4);

  group('isActiveOn', () {
    test('true inside the date range', () {
      expect(ScheduleLogic.isActiveOn(med(end: DateTime(2026, 11, 10)), day), isTrue);
    });
    test('false before start and after end', () {
      expect(ScheduleLogic.isActiveOn(med(start: DateTime(2026, 11, 5)), day), isFalse);
      expect(ScheduleLogic.isActiveOn(med(end: DateTime(2026, 11, 3)), day), isFalse);
    });
    test('end date itself still counts', () {
      expect(ScheduleLogic.isActiveOn(med(end: DateTime(2026, 11, 4, 0, 0)), day), isTrue);
    });
    test('archived medicine is never active', () {
      expect(ScheduleLogic.isActiveOn(med(active: false), day), isFalse);
    });
  });

  group('dosesForDay', () {
    test('creates one pending dose per time, sorted across medicines', () {
      final doses = ScheduleLogic.dosesForDay([
        med(id: 'a', times: const [DoseTime(20, 0)]),
        med(id: 'b', times: const [DoseTime(8, 0), DoseTime(14, 0)]),
      ], day);

      expect(doses.map((d) => d.scheduledAt.hour), [8, 14, 20]);
      expect(doses.map((d) => d.medId), ['b', 'b', 'a']);
      expect(doses.every((d) => d.status == DoseStatus.pending), isTrue);
    });

    test('dose ids are deterministic', () {
      final d = ScheduleLogic.dosesForDay([med(id: 'x', times: const [DoseTime(8, 5)])], day);
      expect(d.single.id, 'x_20261104_0805');
    });
  });

  group('isMissed (30-minute window)', () {
    final log = DoseLog(id: 'l', medId: 'm', scheduledAt: DateTime(2026, 11, 4, 8));

    test('not missed at 29 minutes', () {
      expect(ScheduleLogic.isMissed(log, DateTime(2026, 11, 4, 8, 29)), isFalse);
    });
    test('missed at exactly 30 minutes', () {
      expect(ScheduleLogic.isMissed(log, DateTime(2026, 11, 4, 8, 30)), isTrue);
    });
    test('a taken dose is never missed', () {
      final taken = log.copyWith(status: DoseStatus.taken);
      expect(ScheduleLogic.isMissed(taken, DateTime(2026, 11, 4, 12)), isFalse);
    });
  });

  group('adherencePercent', () {
    final now = DateTime(2026, 11, 4, 21);
    DoseLog at(int h, DoseStatus s) =>
        DoseLog(id: '$h', medId: 'm', scheduledAt: DateTime(2026, 11, 4, h), status: s);

    test('3 taken out of 4 due is 75%', () {
      final logs = [
        at(8, DoseStatus.taken),
        at(12, DoseStatus.taken),
        at(16, DoseStatus.taken),
        at(18, DoseStatus.pending), // >30 min ago → counts as missed
      ];
      expect(ScheduleLogic.adherencePercent(logs, now), 75);
    });

    test('doses still inside their window are ignored', () {
      final logs = [at(8, DoseStatus.taken), at(21, DoseStatus.pending)];
      expect(ScheduleLogic.adherencePercent(logs, now), 100);
    });

    test('no due doses means 100%', () {
      expect(ScheduleLogic.adherencePercent(const [], now), 100);
    });
  });

  group('refill', () {
    test('20 tablets at 2 per day lasts 10 days', () {
      expect(ScheduleLogic.daysOfStockLeft(med(stock: 20)), 10);
      expect(ScheduleLogic.needsRefill(med(stock: 20)), isFalse);
    });
    test('8 tablets at 2 per day triggers the 5-day warning', () {
      expect(ScheduleLogic.daysOfStockLeft(med(stock: 8)), 4);
      expect(ScheduleLogic.needsRefill(med(stock: 8)), isTrue);
    });
    test('stock never goes negative', () {
      expect(ScheduleLogic.stockAfterDose(med(stock: 1, unitsPerDose: 2)), 0);
    });
  });
}
