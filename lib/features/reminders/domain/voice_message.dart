import 'package:intl/intl.dart';

import '../../medications/presentation/medicine_labels.dart';
import 'reminder_planner.dart';

/// The words of a voice reminder: what Medi says, and the notification that
/// goes with it. Pure text, so it is easy to unit test.
class VoiceMessage {
  VoiceMessage._();

  /// Replaced by the phone with the time left when it speaks ("5 minutes").
  static const minutesToken = '{minutes}';

  /// "In {minutes}, it's time to take your medicine. Napa, 500 milligrams,
  /// 1 tablet."
  static String speech(PlannedReminder p) {
    final meds = p.medications;
    final noun = meds.length == 1 ? 'medicine' : '${meds.length} medicines';
    final list = [
      for (final m in meds)
        [
          m.name.trim(),
          if (m.strength.trim().isNotEmpty) _spokenUnits(m.strength.trim()),
          MedicineLabels.amount(m.form, m.unitsPerDose),
        ].join(', '),
    ];
    return "In $minutesToken, it's time to take your $noun. ${list.join('. ')}.";
  }

  /// "Coming up: Napa at 8:00 PM" / "Coming up: 3 medicines at 8:00 PM".
  static String title(PlannedReminder p) {
    final meds = p.medications;
    final what = meds.length == 1 ? meds.first.name : '${meds.length} medicines';
    return 'Coming up: $what at ${DateFormat.jm().format(p.at)}';
  }

  /// One line per medicine.
  static String body(PlannedReminder p) {
    final meds = p.medications;
    if (meds.length == 1) return 'Get ready to take ${MedicineLabels.detail(meds.first)}';
    return [for (final m in meds) '${m.name}: ${MedicineLabels.detail(m)}'].join('\n');
  }

  static final _unit = RegExp(r'(\d)?\s*(?<![a-z])(mcg|µg|mg|ml|g|iu)(?![a-z])', caseSensitive: false);

  /// "500 mg" and "500mg" → "500 milligrams", so units are not spelled out.
  static String _spokenUnits(String strength) => strength.replaceAllMapped(_unit, (m) {
        final word = switch (m[2]!.toLowerCase()) {
          'mcg' || 'µg' => 'micrograms',
          'mg' => 'milligrams',
          'ml' => 'millilitres',
          'g' => 'grams',
          _ => 'units',
        };
        return m[1] == null ? word : '${m[1]} $word';
      });
}
