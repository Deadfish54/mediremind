import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mediremind/core/router/app_router.dart';
import 'package:mediremind/core/theme/app_theme.dart';
import 'package:mediremind/features/auth/auth_providers.dart';
import 'package:mediremind/features/medications/data/medication_repository.dart';
import 'package:mediremind/features/medications/domain/dose_log.dart';
import 'package:mediremind/features/medications/domain/medication.dart';
import 'package:mediremind/features/medications/medication_providers.dart';
import 'package:mediremind/features/reminders/data/voice_reminder_scheduler.dart';
import 'package:mediremind/features/reminders/domain/voice_message.dart';
import 'package:mediremind/features/reminders/reminder_providers.dart';
import 'package:mediremind/features/reports/data/report_sharer.dart';
import 'package:mediremind/features/reports/report_providers.dart';
import 'package:mediremind/features/reports/presentation/day_bars.dart';

class FakeRepo implements MedicationRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class FakeSharer extends ReportSharer {
  FakeSharer({required this.canShare});

  final bool canShare;
  String? shared;
  String? copied;

  @override
  Future<bool> share({required String subject, required String text}) async {
    if (canShare) shared = text;
    return canShare;
  }

  @override
  Future<void> copy(String text) async => copied = text;
}

class FakeVoice extends VoiceReminderScheduler {
  @override
  bool get isSupported => true;
  @override
  Future<VoiceSettings> settings() async =>
      const VoiceSettings(enabled: true, language: VoiceLanguage.english);
}

final now = DateTime(2026, 12, 2, 13, 0);

Medication med(String id, String name, List<DoseTime> times, {int stock = 60, DateTime? start, DateTime? end}) =>
    Medication(
      id: id,
      name: name,
      strength: '500 mg',
      form: MedicineForm.tablet,
      times: times,
      startDate: start ?? DateTime(2026, 11, 1),
      endDate: end,
      stockCount: stock,
    );

final meds = [
  med('a', 'Napa', const [DoseTime(8, 0), DoseTime(20, 0)]),
  med('b', 'Seclo', const [DoseTime(7, 30)], stock: 2),
  med('c', 'Azith', const [DoseTime(9, 0)], end: DateTime(2026, 11, 20)),
];

List<DoseLog> weekOfLogs() => [
      for (var back = 0; back < 7; back++)
        for (final (id, h, m) in [('a', 8, 0), ('a', 20, 0), ('b', 7, 30)])
          if (!(back == 0 && h == 20) && !(back == 2 && id == 'b'))
            DoseLog(
              id: DoseLog.idFor(id, DateTime(2026, 12, 2 - back, h, m)),
              medId: id,
              scheduledAt: DateTime(2026, 12, 2 - back, h, m),
              status: DoseStatus.taken,
            ),
    ];

Future<void> pumpApp(
  WidgetTester tester, {
  List<Medication>? medicines,
  bool notifications = true,
  double textScale = 1,
  Size size = const Size(411, 1600),
  List<Override> overrides = const [],
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final list = medicines ?? meds;
  final router = GoRouter(routes: [
    mainTabs(),
    GoRoute(path: AppRoutes.addMedicine, builder: (_, __) => const Text('ADD SCREEN')),
  ]);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      authStateProvider.overrideWith((ref) => Stream.value(null)),
      nowProvider.overrideWithValue(now),
      medicationRepositoryProvider.overrideWithValue(FakeRepo()),
      medicationsProvider.overrideWith((ref) => Stream.value(list)),
      allMedicationsProvider.overrideWith((ref) => Stream.value(list)),
      todayLogsProvider.overrideWith((ref) => Stream.value(const [])),
      reportLogsProvider.overrideWith((ref) => Stream.value(list.isEmpty ? const [] : weekOfLogs())),
      remindersEnabledProvider.overrideWith((ref) async => notifications),
      remindersOnTimeProvider.overrideWith((ref) async => true),
      voiceReminderSchedulerProvider.overrideWithValue(FakeVoice()),
      ...overrides,
    ],
    child: MaterialApp.router(
      theme: AppTheme.light,
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: true, // Medi holds still
        ),
        child: child!,
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

Future<void> open(WidgetTester tester, String tab) async {
  await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(tab)));
  await tester.pumpAndSettle();
}

void main() {
  // The real font, so the layout checks mean something.
  setUpAll(() async {
    final loader = FontLoader(AppTheme.fontFamily);
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
      final bytes = File('assets/fonts/PlusJakartaSans-$weight.ttf').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  });

  final fab = find.byKey(const Key('add_medicine_fab'));

  testWidgets('moves between the four tabs', (tester) async {
    await pumpApp(tester);
    expect(find.text('Good afternoon'), findsOneWidget);

    await open(tester, 'Medicines');
    expect(find.text('2 medicines, 1 needs a refill'), findsOneWidget);

    await open(tester, 'Report');
    expect(find.text('How your doses are going'), findsOneWidget);

    await open(tester, 'Settings');
    expect(find.byKey(const Key('sign_out')), findsOneWidget);
  });

  testWidgets('the Add button shows where medicines are listed', (tester) async {
    await pumpApp(tester);
    expect(fab, findsOneWidget);
    await open(tester, 'Report');
    expect(fab, findsNothing);
    await open(tester, 'Medicines');
    await tester.tap(fab);
    await tester.pumpAndSettle();
    expect(find.text('ADD SCREEN'), findsOneWidget);
  });

  testWidgets('back returns to Today before leaving the app', (tester) async {
    await pumpApp(tester);
    await open(tester, 'Report');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Good afternoon'), findsOneWidget);
  });

  testWidgets('the account button opens Settings', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const Key('account_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sign_out')), findsOneWidget);
  });

  testWidgets('medicines: refills first, finished courses apart', (tester) async {
    await pumpApp(tester);
    await open(tester, 'Medicines');
    double top(String text) => tester.getTopLeft(find.text(text).last).dy;
    expect(top('Seclo'), lessThan(top('Napa')));
    expect(top('Napa'), lessThan(top('Finished')));
    expect(top('Finished'), lessThan(top('Azith')));
    expect(find.text('Ended 20 Nov 2026'), findsOneWidget);
  });

  testWidgets('report: totals, day details and missed doses', (tester) async {
    await pumpApp(tester);
    await open(tester, 'Report');
    // 7 days of 3 doses; 8 PM today is still to come, Seclo missed once.
    expect(find.text('19 of 20 in 7 days'), findsOneWidget);
    expect(find.text('95%'), findsOneWidget);
    expect(find.text('2 full days in a row'), findsNothing); // today is not complete yet

    final detail = find.byKey(const Key('report_day_detail'));
    expect(find.descendant(of: detail, matching: find.text('2 of 2 taken, 1 still to come')), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Monday 30 November: 2 of 3 taken'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: detail, matching: find.text('2 of 3 taken, 1 missed')), findsOneWidget);

    // One day at a time with the arrows, or by sliding across the bars.
    await tester.tap(find.byKey(const Key('report_day_after')));
    await tester.pumpAndSettle();
    expect(find.descendant(of: detail, matching: find.text('Tuesday, 1 December')), findsOneWidget);
    final bars = tester.getRect(find.byType(DayBars));
    await tester.dragFrom(Offset(bars.right - 8, bars.top + 60), Offset(-bars.width, 0));
    await tester.pumpAndSettle();
    expect(find.descendant(of: detail, matching: find.text('Thursday, 26 November')), findsOneWidget);

    await tester.tap(find.text('30 days'));
    await tester.pumpAndSettle();
    expect(find.textContaining('in 30 days'), findsOneWidget);
    expect(find.byKey(const Key('report_show_all')), findsOneWidget);
  });

  group('share with doctor', () {
    Future<FakeSharer> share(WidgetTester tester, {required bool canShare}) async {
      final sharer = FakeSharer(canShare: canShare);
      await pumpApp(tester, overrides: [reportSharerProvider.overrideWithValue(sharer)]);
      await open(tester, 'Report');
      await tester.tap(find.byKey(const Key('report_share')));
      await tester.pumpAndSettle();
      return sharer;
    }

    testWidgets('sends the report to the share sheet', (tester) async {
      final sharer = await share(tester, canShare: true);
      expect(sharer.shared, contains('Doses taken: 19 of 20 (95%)'));
      expect(sharer.copied, isNull);
      expect(find.textContaining('Report copied'), findsNothing);
    });

    testWidgets('copies it where there is no share sheet', (tester) async {
      final sharer = await share(tester, canShare: false);
      expect(sharer.copied, contains('Missed doses'));
      expect(find.text('Report copied. Paste it into a message to your doctor.'), findsOneWidget);
    });
  });

  testWidgets('settings: shows what is off and offers to fix it', (tester) async {
    await pumpApp(tester, notifications: false);
    await open(tester, 'Settings');
    final row = find.byKey(const Key('settings_notifications'));
    expect(find.descendant(of: row, matching: find.text('Turn on')), findsOneWidget);
    expect(
      find.descendant(of: find.byKey(const Key('settings_on_time')), matching: find.text('Allowed')),
      findsOneWidget,
    );
  });

  testWidgets('without medicines every tab explains what to do', (tester) async {
    await pumpApp(tester, medicines: const []);
    expect(find.text('No medicines yet'), findsOneWidget);
    expect(fab, findsNothing);
    await open(tester, 'Medicines');
    expect(find.text('No medicines yet'), findsOneWidget);
    await open(tester, 'Report');
    expect(find.text('Nothing to report yet'), findsOneWidget);
  });

  testWidgets('medicines with nothing due today are not "No medicines yet"', (tester) async {
    await pumpApp(tester, medicines: [med('f', 'Later', const [DoseTime(8, 0)], start: DateTime(2026, 12, 9))]);
    expect(find.text('Nothing to take today'), findsOneWidget);
    expect(fab, findsOneWidget);
  });

  testWidgets('every tab fits a small phone with very large text', (tester) async {
    await pumpApp(tester, textScale: 2, size: const Size(320, 2600));
    for (final tab in ['Medicines', 'Report', 'Settings', 'Today']) {
      await open(tester, tab);
      expect(tester.takeException(), isNull, reason: tab);
    }
  });
}
