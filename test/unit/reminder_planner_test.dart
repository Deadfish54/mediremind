import 'package:flutter_test/flutter_test.dart';
import 'package:mediremind/features/medications/domain/dose_log.dart';
import 'package:mediremind/features/medications/domain/medication.dart';
import 'package:mediremind/features/reminders/domain/reminder_planner.dart';

Medication med(
  String id,
  List<DoseTime> times, {
  DateTime? start,
  DateTime? end,
  bool active = true,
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
    );

void main() {
  final now = DateTime(2026, 11, 4, 12, 0); // noon

  test('nothing to plan without medicines', () {
    expect(ReminderPlanner.plan(const [], now), isEmpty);
  });

  test('skips times that have already passed today', () {
    final plans = ReminderPlanner.plan([med('a', const [DoseTime(8, 0), DoseTime(20, 0)])], now);
    expect(plans.first.at, DateTime(2026, 11, 4, 20, 0));
    expect(plans[1].at, DateTime(2026, 11, 5, 8, 0));
  });

  test('groups medicines due at the same minute into one reminder', () {
    final plans = ReminderPlanner.plan([
      med('a', const [DoseTime(20, 0)]),
      med('b', const [DoseTime(20, 0)]),
      med('c', const [DoseTime(21, 0)]),
    ], now);
    expect(plans.first.at, DateTime(2026, 11, 4, 20, 0));
    expect(plans.first.medications.map((m) => m.id), ['a', 'b']);
    expect(plans[1].medications.map((m) => m.id), ['c']);
  });

  test('leaves out doses already taken or skipped', () {
    final taken = DoseLog.idFor('a', DateTime(2026, 11, 4, 20, 0));
    final plans = ReminderPlanner.plan(
      [med('a', const [DoseTime(20, 0)])],
      now,
      handled: {taken},
    );
    expect(plans.first.at, DateTime(2026, 11, 5, 20, 0));
  });

  test('respects start and end dates, and archived medicines', () {
    final plans = ReminderPlanner.plan([
      med('later', const [DoseTime(9, 0)], start: DateTime(2026, 11, 6)),
      med('ends', const [DoseTime(9, 0)], end: DateTime(2026, 11, 5)),
      med('gone', const [DoseTime(9, 0)], active: false),
    ], now);
    final days = plans.map((p) => '${p.at.day}:${p.medications.map((m) => m.id).join('+')}');
    expect(days.take(3), ['5:ends', '6:later', '7:later']);
    expect(plans.any((p) => p.medications.any((m) => m.id == 'gone')), isFalse);
  });

  test('plans at most maxDays ahead', () {
    final plans = ReminderPlanner.plan([med('a', const [DoseTime(20, 0)])], now);
    expect(plans, hasLength(ReminderPlanner.maxDays));
  });

  test('never exceeds the alarm budget, and ids are unique', () {
    final many = [
      for (var i = 0; i < 40; i++) med('m$i', [for (var h = 0; h < 24; h += 2) DoseTime(h, i % 60)]),
    ];
    final plans = ReminderPlanner.plan(many, now);
    expect(plans.length, lessThanOrEqualTo(ReminderPlanner.maxReminders));
    expect(plans.map((p) => p.id).toSet(), hasLength(plans.length));
  });
}
