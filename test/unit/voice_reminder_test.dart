import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediremind/features/medications/domain/medication.dart';
import 'package:mediremind/features/reminders/data/voice_reminder_scheduler.dart';
import 'package:mediremind/features/reminders/domain/reminder_planner.dart';
import 'package:mediremind/features/reminders/domain/voice_message.dart';

Medication med(String name, {String strength = '', MedicineForm form = MedicineForm.tablet, int units = 1}) =>
    Medication(
      id: name,
      name: name,
      strength: strength,
      form: form,
      times: const [DoseTime(20, 0)],
      startDate: DateTime(2026, 11, 1),
      unitsPerDose: units,
    );

PlannedReminder at(DateTime time, List<Medication> meds) => PlannedReminder(id: 1, at: time, medications: meds);

void main() {
  final eight = DateTime(2026, 11, 4, 20, 0);

  group('VoiceMessage', () {
    test('names the medicine, its strength and how much to take', () {
      expect(
        VoiceMessage.english(at(eight, [med('Napa', strength: '500 mg')])),
        "In {minutes}, it's time to take your medicine. Napa, 500 milligrams, 1 tablet.",
      );
    });

    test('lists every medicine due at the same time', () {
      expect(
        VoiceMessage.english(at(eight, [
          med('Napa', strength: '500mg', units: 2),
          med('Tusca', strength: '5 mg/5 ml', form: MedicineForm.syrup),
          med('Vitamin D', strength: '1000 IU', form: MedicineForm.capsule),
        ])),
        "In {minutes}, it's time to take your 3 medicines. "
        'Napa, 500 milligrams, 2 tablets. '
        'Tusca, 5 milligrams/5 millilitres, 1 dose. '
        'Vitamin D, 1000 units, 1 capsule.',
      );
    });

    test('leaves out a missing strength', () {
      expect(VoiceMessage.english(at(eight, [med('Napa')])), endsWith('Napa, 1 tablet.'));
    });

    test('says the same in Bangla, with Bangla numbers and units', () {
      expect(
        VoiceMessage.bangla(at(eight, [med('Napa', strength: '500 mg')])),
        'আর {minutes} পরে আপনার ওষুধ নেওয়ার সময়। Napa, ৫০০ মিলিগ্রাম, ১টি ট্যাবলেট।',
      );
      expect(
        VoiceMessage.bangla(at(eight, [
          med('Napa', strength: '0.5g', units: 2),
          med('Tusca', form: MedicineForm.syrup),
          med('Insulin', strength: '10 IU', form: MedicineForm.injection),
        ])),
        'আর {minutes} পরে আপনার ৩টি ওষুধ নেওয়ার সময়। '
        'Napa, ০.৫ গ্রাম, ২টি ট্যাবলেট। Tusca, ১ ডোজ। Insulin, ১০ ইউনিট, ১টি ইনজেকশন।',
      );
    });

    test('samples mention the five minutes in both languages', () {
      expect(VoiceMessage.sampleEnglish, contains('5 minutes'));
      expect(VoiceMessage.sampleBangla, contains('৫ মিনিট'));
    });

    test('notification gives the real dose time', () {
      final p = at(eight, [med('Napa', strength: '500 mg')]);
      expect(VoiceMessage.title(p), matches(RegExp(r'^Coming up: Napa at 8:00\sPM$')));
      expect(VoiceMessage.body(p), 'Get ready to take 500 mg · 1 tablet');
    });
  });

  group('VoiceReminderScheduler', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    const scheduler = VoiceReminderScheduler();
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late List<MethodCall> calls;

    setUp(() {
      calls = [];
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      messenger.setMockMethodCallHandler(VoiceReminderScheduler.channel, (call) async {
        calls.add(call);
        return switch (call.method) {
          'settings' => {'enabled': true, 'language': 'bn'},
          'playSample' => 'LANGUAGE_MISSING',
          _ => null,
        };
      });
    });

    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
      messenger.setMockMethodCallHandler(VoiceReminderScheduler.channel, null);
    });

    test('speaks exactly five minutes before the dose', () async {
      await scheduler.replaceAll([at(eight, [med('Napa')])], DateTime(2026, 11, 4, 12));
      final plan = calls.single.arguments as List;
      expect(plan.single['at'], DateTime(2026, 11, 4, 19, 55).millisecondsSinceEpoch);
      expect(plan.single['doseAt'], eight.millisecondsSinceEpoch);
      expect(plan.single['english'], contains("it's time to take your medicine"));
      expect(plan.single['bangla'], contains('ওষুধ নেওয়ার সময়'));
    });

    test('a dose just after midnight speaks the evening before', () {
      expect(at(DateTime(2026, 11, 5, 0, 2), [med('Napa')]).voiceAt, DateTime(2026, 11, 4, 23, 57));
    });

    test('does not repeat itself once the heads-up time has passed', () async {
      await scheduler.replaceAll([at(eight, [med('Napa')])], DateTime(2026, 11, 4, 19, 55));
      expect(calls.single.arguments, isEmpty);
    });

    test('an empty plan clears what was scheduled', () async {
      await scheduler.replaceAll(const [], eight);
      expect(calls.single.method, 'replaceAll');
      expect(calls.single.arguments, isEmpty);
    });

    test('reads and saves the choices', () async {
      final settings = await scheduler.settings();
      expect(settings.enabled, isTrue);
      expect(settings.language, VoiceLanguage.bangla);
      await scheduler.setEnabled(false);
      expect((calls.last.method, calls.last.arguments), ('setEnabled', false));
      await scheduler.setLanguage(VoiceLanguage.both);
      expect((calls.last.method, calls.last.arguments), ('setLanguage', 'both'));
    });

    test('a sample sends both languages and reports a missing Bangla voice', () async {
      expect(await scheduler.playSample(VoiceLanguage.bangla), VoiceOutcome.languageMissing);
      expect(calls.single.arguments, {
        'language': 'bn',
        'english': VoiceMessage.sampleEnglish,
        'bangla': VoiceMessage.sampleBangla,
      });
    });

    test('does nothing where speaking in the background is impossible', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await scheduler.replaceAll([at(eight, [med('Napa')])], DateTime(2026, 11, 4, 12));
      expect((await scheduler.settings()).enabled, isFalse);
      expect(calls, isEmpty);
    });
  });
}
