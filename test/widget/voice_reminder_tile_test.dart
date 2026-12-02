import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediremind/features/reminders/data/voice_reminder_scheduler.dart';
import 'package:mediremind/features/reminders/presentation/voice_reminder_tile.dart';
import 'package:mediremind/features/reminders/reminder_providers.dart';

class FakeScheduler extends VoiceReminderScheduler {
  FakeScheduler({this.supported = true, this.failToSave = false});

  final bool supported;
  final bool failToSave;
  bool enabled = true;

  @override
  bool get isSupported => supported;

  @override
  Future<bool> isEnabled() async => enabled;

  @override
  Future<void> setEnabled(bool value) async {
    if (failToSave) throw Exception('no storage');
    enabled = value;
  }
}

void main() {
  Future<void> pump(WidgetTester tester, FakeScheduler scheduler) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [voiceReminderSchedulerProvider.overrideWithValue(scheduler)],
      child: const MaterialApp(home: Scaffold(body: VoiceReminderTile())),
    ));
    await tester.pumpAndSettle();
  }

  final tile = find.byKey(const Key('voice_reminders_switch'));
  bool isOn(WidgetTester tester) => tester.widget<SwitchListTile>(tile).value;

  testWidgets('is on by default, and can be turned off', (tester) async {
    final scheduler = FakeScheduler();
    await pump(tester, scheduler);
    expect(isOn(tester), isTrue);
    expect(find.text('Medi speaks 5 minutes before each medicine'), findsOneWidget);

    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(isOn(tester), isFalse);
    expect(scheduler.enabled, isFalse);
  });

  testWidgets('flips back when the choice could not be saved', (tester) async {
    await pump(tester, FakeScheduler(failToSave: true));
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(isOn(tester), isTrue);
  });

  testWidgets('is hidden where voice reminders are not supported', (tester) async {
    await pump(tester, FakeScheduler(supported: false));
    expect(tile, findsNothing);
  });
}
