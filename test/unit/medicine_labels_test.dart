import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediremind/features/medications/domain/medication.dart';
import 'package:mediremind/features/medications/medication_providers.dart';
import 'package:mediremind/features/medications/presentation/medicine_labels.dart';

Medication med({
  String strength = '500 mg',
  MedicineForm form = MedicineForm.tablet,
  int stock = 30,
  int unitsPerDose = 1,
  List<DoseTime> times = const [DoseTime(8, 0), DoseTime(20, 0)],
}) =>
    Medication(
      id: 'm1',
      name: 'Napa',
      strength: strength,
      form: form,
      times: times,
      startDate: DateTime(2026, 11, 1),
      stockCount: stock,
      unitsPerDose: unitsPerDose,
    );

void main() {
  group('MedicineLabels.amount', () {
    test('singular and plural units', () {
      expect(MedicineLabels.amount(MedicineForm.tablet, 1), '1 tablet');
      expect(MedicineLabels.amount(MedicineForm.capsule, 2), '2 capsules');
      expect(MedicineLabels.amount(MedicineForm.syrup, 1), '1 dose');
      expect(MedicineLabels.amount(MedicineForm.drops, 3), '3 doses');
    });
  });

  group('MedicineLabels.detail', () {
    test('strength and amount', () {
      expect(MedicineLabels.detail(med()), '500 mg · 1 tablet');
    });
    test('amount only when there is no strength', () {
      expect(MedicineLabels.detail(med(strength: '  ', unitsPerDose: 2)), '2 tablets');
    });
  });

  group('MedicineLabels.refillWarning', () {
    // Two doses a day of one tablet each.
    test('none when 5 or more days are left', () {
      expect(MedicineLabels.refillWarning(med(stock: 10)), isNull);
    });
    test('days left when running low', () {
      expect(MedicineLabels.refillWarning(med(stock: 8)), 'Refill soon · 4 days left');
      expect(MedicineLabels.refillWarning(med(stock: 2)), 'Refill soon · 1 day left');
    });
    test('refill today when less than a day is left', () {
      expect(MedicineLabels.refillWarning(med(stock: 1)), 'Refill today');
    });
    test('out of stock at zero', () {
      expect(MedicineLabels.refillWarning(med(stock: 0)), 'Out of stock');
    });
  });

  group('todayProvider', () {
    ProviderContainer at(DateTime time) {
      final c = ProviderContainer(overrides: [nowProvider.overrideWithValue(time)]);
      addTearDown(c.dispose);
      return c;
    }

    test('is the calendar date of the current time', () {
      expect(at(DateTime(2026, 11, 4, 23, 59)).read(todayProvider), DateTime(2026, 11, 4));
    });
    test('rolls over at midnight', () {
      expect(at(DateTime(2026, 11, 5, 0, 0)).read(todayProvider), DateTime(2026, 11, 5));
    });
  });
}
