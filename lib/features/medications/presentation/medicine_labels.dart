import 'package:flutter/material.dart';

import '../domain/medication.dart';
import '../domain/schedule_logic.dart';

/// User-facing words and icons for medicines, shared by every screen so the
/// same medicine always looks and reads the same.
class MedicineLabels {
  MedicineLabels._();

  static String form(MedicineForm f) => switch (f) {
        MedicineForm.tablet => 'Tablet',
        MedicineForm.capsule => 'Capsule',
        MedicineForm.syrup => 'Syrup',
        MedicineForm.injection => 'Injection',
        MedicineForm.drops => 'Drops',
        MedicineForm.other => 'Other',
      };

  static IconData icon(MedicineForm f) => switch (f) {
        MedicineForm.tablet => Icons.medication_rounded,
        MedicineForm.capsule => Icons.medication_outlined,
        MedicineForm.syrup => Icons.local_drink_rounded,
        MedicineForm.injection => Icons.vaccines_rounded,
        MedicineForm.drops => Icons.water_drop_rounded,
        MedicineForm.other => Icons.healing_rounded,
      };

  /// Plural unit name used for stock fields: "Tablets", "Doses", ...
  static String units(MedicineForm f) => switch (f) {
        MedicineForm.tablet => 'Tablets',
        MedicineForm.capsule => 'Capsules',
        MedicineForm.injection => 'Injections',
        MedicineForm.syrup || MedicineForm.drops || MedicineForm.other => 'Doses',
      };

  /// "1 tablet", "2 capsules", "1 dose".
  static String amount(MedicineForm f, int n) {
    final unit = switch (f) {
      MedicineForm.tablet => 'tablet',
      MedicineForm.capsule => 'capsule',
      MedicineForm.injection => 'injection',
      MedicineForm.syrup || MedicineForm.drops || MedicineForm.other => 'dose',
    };
    return '$n ${n == 1 ? unit : '${unit}s'}';
  }

  /// "500 mg · 1 tablet": strength plus how much to take each time.
  static String detail(Medication m) {
    final amount = MedicineLabels.amount(m.form, m.unitsPerDose);
    final strength = m.strength.trim();
    return strength.isEmpty ? amount : '$strength · $amount';
  }

  /// Advice for the details sheet, which already shows the days left;
  /// null when there is enough stock.
  static String? refillAdvice(Medication m) {
    if (!ScheduleLogic.needsRefill(m)) return null;
    if (m.stockCount <= 0) return 'Out of stock. Refill now.';
    if (ScheduleLogic.daysOfStockLeft(m) == 0) return 'Less than a day left. Refill today.';
    return 'Running low. Refill soon.';
  }

  /// Short refill warning for cards, or null when there is enough stock.
  static String? refillWarning(Medication m) {
    if (!ScheduleLogic.needsRefill(m)) return null;
    final days = ScheduleLogic.daysOfStockLeft(m);
    if (m.stockCount <= 0) return 'Out of stock';
    if (days == 0) return 'Refill today';
    return 'Refill soon · $days ${days == 1 ? 'day' : 'days'} left';
  }
}
