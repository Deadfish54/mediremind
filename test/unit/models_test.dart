import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediremind/core/utils/validators.dart';
import 'package:mediremind/features/auth/data/auth_repository.dart';
import 'package:mediremind/features/auth/domain/app_user.dart';
import 'package:mediremind/features/medications/domain/dose_log.dart';
import 'package:mediremind/features/medications/domain/medication.dart';

void main() {
  group('DoseTime', () {
    test('parses and formats HH:mm', () {
      final t = DoseTime.parse('08:05');
      expect(t.hour, 8);
      expect(t.minute, 5);
      expect(t.format(), '08:05');
    });
    test('rejects bad input', () {
      expect(() => DoseTime.parse('8am'), throwsFormatException);
    });
  });

  group('Medication JSON', () {
    test('round-trips through toJson / fromJson', () {
      final original = Medication(
        id: 'm1',
        name: 'Seclo',
        strength: '20 mg',
        form: MedicineForm.capsule,
        times: const [DoseTime(20, 0), DoseTime(8, 0)],
        startDate: DateTime(2026, 11, 1),
        stockCount: 14,
      );
      final copy = Medication.fromJson('m1', original.toJson());

      expect(copy.name, 'Seclo');
      expect(copy.form, MedicineForm.capsule);
      expect(copy.times, const [DoseTime(8, 0), DoseTime(20, 0)]); // sorted
      expect(copy.startDate, DateTime(2026, 11, 1));
      expect(copy.endDate, isNull);
      expect(copy.stockCount, 14);
      expect(copy.scheduleSince, isNull); // medicines saved by older versions
      expect(copy.stoppedAt, isNull);
    });

    test('keeps when the schedule was set and when it was stopped', () {
      final med = Medication(
        id: 'm1',
        name: 'Napa',
        strength: '',
        form: MedicineForm.tablet,
        times: const [DoseTime(8, 0)],
        startDate: DateTime(2026, 11, 1),
        scheduleSince: DateTime(2026, 11, 3, 10, 30),
      );
      final json = med.toJson();
      expect(Medication.fromJson('m1', json).scheduleSince, DateTime(2026, 11, 3, 10, 30));
      // Only the repository writes stoppedAt, so editing can never clear it.
      expect(json.containsKey('stoppedAt'), isFalse);
      final stopped = Medication.fromJson('m1', {
        ...json,
        'active': false,
        'stoppedAt': Timestamp.fromDate(DateTime(2026, 11, 20)),
      });
      expect(stopped.stoppedAt, DateTime(2026, 11, 20));
    });
  });

  group('DoseLog JSON', () {
    test('round-trips status and times', () {
      final log = DoseLog(
        id: 'x',
        medId: 'm1',
        scheduledAt: DateTime(2026, 11, 4, 8),
        status: DoseStatus.taken,
        takenAt: DateTime(2026, 11, 4, 8, 10),
      );
      final json = log.toJson();
      expect(json['scheduledAt'], isA<Timestamp>());
      final copy = DoseLog.fromJson('x', json);
      expect(copy.status, DoseStatus.taken);
      expect(copy.takenAt, DateTime(2026, 11, 4, 8, 10));
    });
  });

  group('AppUser JSON', () {
    test('defaults missing lists and language', () {
      final u = AppUser.fromJson('u1', {'name': 'Abba', 'email': 'a@b.com', 'role': 'patient'});
      expect(u.role, UserRole.patient);
      expect(u.language, 'bn');
      expect(u.caregiverIds, isEmpty);
    });
  });

  group('Validators', () {
    test('email', () {
      expect(Validators.email(''), isNotNull);
      expect(Validators.email('not-an-email'), isNotNull);
      expect(Validators.email('mahbub@edu.ac.bd'), isNull);
    });
    test('password needs 8+ characters', () {
      expect(Validators.password('short'), isNotNull);
      expect(Validators.password('longenough'), isNull);
    });
  });

  test('friendly auth messages hide raw Firebase codes', () {
    expect(friendlyAuthMessage('invalid-credential'), 'Email or password is incorrect.');
    expect(friendlyAuthMessage('some-new-code'), 'Something went wrong. Please try again.');
  });
}
