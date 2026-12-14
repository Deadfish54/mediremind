import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediremind/features/reminders/data/voice_reminder_scheduler.dart';
import 'package:mediremind/features/reminders/domain/voice_message.dart';
import 'package:mediremind/features/reminders/presentation/voice_reminder_settings.dart';
import 'package:mediremind/features/reminders/reminder_providers.dart';

class FakeScheduler extends VoiceReminderScheduler {
  FakeScheduler({this.supported = true, this.failToSave = false, this.outcome = VoiceOutcome.spoken});

  final bool supported;
  final bool failToSave;
  final VoiceOutcome outcome;
  VoiceSettings saved = const VoiceSettings(enabled: true, language: VoiceLanguage.english);
  final played = <VoiceLanguage>[];
  var installs = 0;

  @override
  bool get isSupported => supported;

  @override
  Future<VoiceSettings> settings() async => saved;

  @override
  Future<void> setEnabled(bool enabled) async {
    if (failToSave) throw Exception('no storage');
    saved = saved.copyWith(enabled: enabled);
  }

  @override
  Future<void> setLanguage(VoiceLanguage language) async {
    if (failToSave) throw Exception('no storage');
    saved = saved.copyWith(language: language);
  }

  @override
  Future<VoiceOutcome> playSample(VoiceLanguage language) async {
    played.add(language);
    return outcome;
  }

  @override
  Future<void> installVoices() async => installs++;
}

void main() {
  Future<void> pump(WidgetTester tester, FakeScheduler scheduler, {double textScale = 1}) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [voiceReminderSchedulerProvider.overrideWithValue(scheduler)],
      child: MaterialApp(
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: textScale,
          maxScaleFactor: textScale,
          child: const Scaffold(body: SingleChildScrollView(child: VoiceReminderSettings())),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  final toggle = find.byKey(const Key('voice_reminders_switch'));
  Finder chip(VoiceLanguage l) => find.byKey(Key('voice_language_${l.code}'));
  final listen = find.byKey(const Key('voice_listen'));
  final install = find.byKey(const Key('voice_install'));

  bool isOn(WidgetTester tester) => tester.widget<SwitchListTile>(toggle).value;
  bool isChosen(WidgetTester tester, VoiceLanguage l) => tester.widget<ChoiceChip>(chip(l)).selected;

  testWidgets('can be turned off, which hides the language choice', (tester) async {
    final scheduler = FakeScheduler();
    await pump(tester, scheduler);
    expect(isOn(tester), isTrue);
    expect(find.text('Medi speaks 5 minutes before each medicine'), findsOneWidget);

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(isOn(tester), isFalse);
    expect(scheduler.saved.enabled, isFalse);
    expect(chip(VoiceLanguage.bangla), findsNothing);
  });

  testWidgets('switches between English, Bangla and both', (tester) async {
    final scheduler = FakeScheduler();
    await pump(tester, scheduler);
    expect(isChosen(tester, VoiceLanguage.english), isTrue);

    for (final language in [VoiceLanguage.bangla, VoiceLanguage.both]) {
      await tester.tap(chip(language));
      await tester.pumpAndSettle();
      expect(isChosen(tester, language), isTrue);
      expect(scheduler.saved.language, language);
    }
  });

  testWidgets('goes back when a choice could not be saved', (tester) async {
    await pump(tester, FakeScheduler(failToSave: true));
    await tester.tap(chip(VoiceLanguage.bangla));
    await tester.pumpAndSettle();
    expect(isChosen(tester, VoiceLanguage.english), isTrue);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(isOn(tester), isTrue);
  });

  testWidgets('Listen plays the chosen language', (tester) async {
    final scheduler = FakeScheduler();
    await pump(tester, scheduler);
    await tester.tap(chip(VoiceLanguage.both));
    await tester.pumpAndSettle();
    await tester.tap(listen);
    await tester.pumpAndSettle();
    expect(scheduler.played, [VoiceLanguage.both]);
    expect(install, findsNothing);
  });

  testWidgets('offers to add the Bangla voice when the phone has none', (tester) async {
    final scheduler = FakeScheduler(outcome: VoiceOutcome.languageMissing);
    await pump(tester, scheduler);
    await tester.tap(chip(VoiceLanguage.bangla));
    await tester.pumpAndSettle();
    await tester.tap(listen);
    await tester.pumpAndSettle();
    await tester.tap(install);
    expect(scheduler.installs, 1);

    // Choosing another language clears the note.
    await tester.tap(chip(VoiceLanguage.english));
    await tester.pumpAndSettle();
    expect(install, findsNothing);
  });

  testWidgets('fits a small phone with very large text', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pump(tester, FakeScheduler(), textScale: 2);
    expect(tester.takeException(), isNull);
    expect(tester.getSize(chip(VoiceLanguage.bangla)).height, greaterThanOrEqualTo(48));
  });

  testWidgets('is hidden where voice reminders are not supported', (tester) async {
    await pump(tester, FakeScheduler(supported: false));
    expect(toggle, findsNothing);
  });
}
