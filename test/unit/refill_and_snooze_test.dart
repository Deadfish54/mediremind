import 'package:flutter_test/flutter_test.dart';
import 'package:mediremind/features/medications/domain/medication.dart';
import 'package:mediremind/features/reminders/data/reminder_notifications.dart';
import 'package:mediremind/features/reminders/domain/reminder_payload.dart';
import 'package:mediremind/features/reminders/domain/reminder_planner.dart';

Medication med(
  String id, {
  int stock = 30,
  List<DoseTime> times = const [DoseTime(8, 0), DoseTime(20, 0)],
  int units = 1,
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
      stockCount: stock,
      unitsPerDose: units,
      active: active,
    );

void main() {
  final now = DateTime(2026, 12, 2, 13, 0);

  group('refill reminders', () {
    PlannedRefill one(Medication m, [DateTime? at]) => ReminderPlanner.planRefills([m], at ?? now).single;

    test('on the morning the stock is first expected to drop below 5 days', () {
      // 20 tablets at 2 a day: 10 days. Below 5 days from 6 days on: 8 Dec.
      final r = one(med('a', stock: 20));
      expect(r.at, DateTime(2026, 12, 8, 10));
      expect(r.daysLeft, 4);
      expect(r.title, 'Med a is running low');
      expect(r.body, 'About 4 days left. Buy more soon, then update the stock in MediRemind.');
    });

    test('a medicine already low is reminded the next morning, or this morning if it is early', () {
      expect(one(med('a', stock: 6)).at, DateTime(2026, 12, 3, 10));
      expect(one(med('a', stock: 6), DateTime(2026, 12, 2, 7)).at, DateTime(2026, 12, 2, 10));
      expect(one(med('a', stock: 6)).daysLeft, 2);
    });

    test('says so when it will run out that day, or is out already', () {
      expect(one(med('a', stock: 1)).body, startsWith('Less than a day left. Buy more today'));
      final out = one(med('a', stock: 0));
      expect(out.title, 'Med a is out of stock');
      expect(out.body, 'Buy more, then update the stock in MediRemind.');
    });

    test('counts the units taken each time', () {
      // 20 tablets at 2 x 2 a day: 5 days; below 5 days tomorrow.
      expect(one(med('a', stock: 20, units: 2)).at, DateTime(2026, 12, 3, 10));
    });

    test('stock lasts longer for a medicine that has not started', () {
      final r = one(med('a', stock: 10, start: DateTime(2026, 12, 10)));
      expect(r.at, DateTime(2026, 12, 11, 10)); // 5 days of stock from 10 Dec
      expect(r.daysLeft, 4);
    });

    test('nothing for a course that ends first, a stopped medicine, or no doses', () {
      expect(ReminderPlanner.planRefills([med('a', stock: 20, end: DateTime(2026, 12, 7))], now), isEmpty);
      expect(ReminderPlanner.planRefills([med('a', stock: 0, active: false)], now), isEmpty);
      expect(ReminderPlanner.planRefills([med('a', stock: 0, times: const [])], now), isEmpty);
    });

    test('never more than the budget', () {
      final many = [for (var i = 0; i < 60; i++) med('$i', stock: 0)];
      expect(ReminderPlanner.planRefills(many, now), hasLength(ReminderPlanner.maxRefills));
    });

    test('refill and snooze ids never meet dose ids or each other', () {
      expect(ReminderNotifications.refillIdBase + ReminderPlanner.maxRefills,
          lessThan(ReminderNotifications.snoozeIdBase));
      expect(ReminderPlanner.maxReminders, lessThan(ReminderNotifications.refillIdBase));
      expect(ReminderNotifications.snoozeId(7), ReminderNotifications.snoozeId(ReminderNotifications.snoozeId(7)));
      expect(ReminderNotifications.isSnooze(ReminderNotifications.snoozeId(400)), isTrue);
      expect(ReminderNotifications.isSnooze(ReminderNotifications.refillIdBase), isFalse);
    });
  });

  group('snoozed reminders', () {
    const payload = ReminderPayload(
      title: 'Time for Napa',
      lines: ['Take 500 mg · 1 tablet · 8:00 PM'],
      doseIds: ['a_20261202_2000'],
      medIds: ['a'],
    );

    test('survive the trip through the notification', () {
      final back = ReminderPayload.tryParse(payload.snoozed(DateTime(2026, 12, 2, 20, 10)).encode())!;
      expect(back.title, payload.title);
      expect(back.lines, payload.lines);
      expect(back.doseIds, payload.doseIds);
      expect(back.medIds, payload.medIds);
      expect(back.snoozedUntil, DateTime(2026, 12, 2, 20, 10));
      expect(ReminderPayload.tryParse('not json'), isNull);
      expect(ReminderPayload.tryParse(null), isNull);
    });

    test('are kept when the plan is rebuilt only while they matter', () {
      final snoozed = payload.snoozed(DateTime(2026, 12, 2, 20, 10));
      bool keep({Set<String> meds = const {'a'}, Set<String> handled = const {}, DateTime? at}) =>
          snoozed.keepAfterReplan(activeMedIds: meds, handled: handled, now: at ?? DateTime(2026, 12, 2, 20, 5));
      expect(keep(), isTrue);
      expect(keep(handled: {'a_20261202_2000'}), isFalse, reason: 'taken in the app meanwhile');
      expect(keep(meds: const {}), isFalse, reason: 'medicine stopped, or signed out');
      expect(keep(at: DateTime(2026, 12, 2, 20, 11)), isFalse, reason: 'already shown');
      expect(payload.keepAfterReplan(activeMedIds: {'a'}, handled: const {}, now: now), isFalse,
          reason: 'a plain reminder is part of the plan');
    });
  });
}
