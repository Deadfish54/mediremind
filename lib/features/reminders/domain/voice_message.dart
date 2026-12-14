import 'package:intl/intl.dart';

import '../../medications/domain/medication.dart';
import '../../medications/presentation/medicine_labels.dart';
import 'reminder_planner.dart';

/// The language(s) Medi speaks. Codes match VoiceLanguage in VoiceSpeaker.kt.
enum VoiceLanguage {
  bangla('bn', 'বাংলা'),
  english('en', 'English'),
  both('both', 'Both');

  const VoiceLanguage(this.code, this.label);

  final String code;
  final String label;

  static VoiceLanguage fromCode(String? code) =>
      values.firstWhere((l) => l.code == code, orElse: () => english);
}

/// The words of a voice reminder: what Medi says, and the notification that
/// goes with it. Pure text, so it is easy to unit test.
class VoiceMessage {
  VoiceMessage._();

  /// Replaced by the phone with the time left when it speaks
  /// ("5 minutes" / "৫ মিনিট").
  static const minutesToken = '{minutes}';

  // --- English -------------------------------------------------------------------

  /// "In {minutes}, it's time to take your medicine. Napa, 500 milligrams,
  /// 1 tablet."
  static String english(PlannedReminder p) {
    final n = p.medications.length;
    final list = [
      for (final m in p.medications)
        [
          m.name.trim(),
          if (m.strength.trim().isNotEmpty) _spokenUnits(m.strength.trim(), _englishUnits),
          MedicineLabels.amount(m.form, m.unitsPerDose),
        ].join(', '),
    ];
    final noun = n == 1 ? 'medicine' : '$n medicines';
    return "In $minutesToken, it's time to take your $noun. ${list.join('. ')}.";
  }

  static final sampleEnglish = 'Hello, I am Medi. I will remind you '
      '${ReminderPlanner.voiceLead.inMinutes} minutes before each medicine.';

  // --- Bangla --------------------------------------------------------------------

  /// "আর {minutes} পরে আপনার ওষুধ নেওয়ার সময়। Napa, ৫০০ মিলিগ্রাম, ১টি ট্যাবলেট।"
  static String bangla(PlannedReminder p) {
    final n = p.medications.length;
    final list = [
      for (final m in p.medications)
        [
          m.name.trim(),
          if (m.strength.trim().isNotEmpty) banglaDigits(_spokenUnits(m.strength.trim(), _banglaUnits)),
          _banglaAmount(m),
        ].join(', '),
    ];
    // "নেওয়া" (take) also fits injections and drops, unlike "খাওয়া" (eat).
    final noun = n == 1 ? 'ওষুধ' : '${banglaDigits('$n')}টি ওষুধ';
    return 'আর $minutesToken পরে আপনার $noun নেওয়ার সময়। ${list.join('। ')}।';
  }

  static final sampleBangla = 'হ্যালো, আমি মেডি। প্রতিটি ওষুধের '
      '${banglaDigits('${ReminderPlanner.voiceLead.inMinutes}')} মিনিট আগে '
      'আমি আপনাকে মনে করিয়ে দেব।';

  static String _banglaAmount(Medication m) {
    final n = banglaDigits('${m.unitsPerDose}');
    return switch (m.form) {
      MedicineForm.tablet => '$nটি ট্যাবলেট',
      MedicineForm.capsule => '$nটি ক্যাপসুল',
      MedicineForm.injection => '$nটি ইনজেকশন',
      MedicineForm.syrup || MedicineForm.drops || MedicineForm.other => '$n ডোজ',
    };
  }

  static String banglaDigits(String s) =>
      s.replaceAllMapped(RegExp('[0-9]'), (m) => '০১২৩৪৫৬৭৮৯'[int.parse(m[0]!)]);

  // --- Notification --------------------------------------------------------------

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

  // --- Units ---------------------------------------------------------------------

  static const _englishUnits = {
    'mcg': 'micrograms',
    'µg': 'micrograms',
    'mg': 'milligrams',
    'ml': 'millilitres',
    'g': 'grams',
    'iu': 'units',
  };

  static const _banglaUnits = {
    'mcg': 'মাইক্রোগ্রাম',
    'µg': 'মাইক্রোগ্রাম',
    'mg': 'মিলিগ্রাম',
    'ml': 'মিলিলিটার',
    'g': 'গ্রাম',
    'iu': 'ইউনিট',
  };

  static final _unit = RegExp(r'(\d)?\s*(?<![a-z])(mcg|µg|mg|ml|g|iu)(?![a-z])', caseSensitive: false);

  /// "500 mg" and "500mg" → "500 milligrams", so units are not spelled out.
  static String _spokenUnits(String strength, Map<String, String> words) =>
      strength.replaceAllMapped(_unit, (m) {
        final word = words[m[2]!.toLowerCase()]!;
        return m[1] == null ? word : '${m[1]} $word';
      });
}
