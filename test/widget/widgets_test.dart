import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediremind/core/widgets/medi_buddy.dart';
import 'package:mediremind/core/widgets/state_views.dart';
import 'package:mediremind/features/auth/presentation/login_screen.dart';
import 'package:mediremind/features/medications/domain/dose_log.dart';
import 'package:mediremind/features/medications/domain/medication.dart';
import 'package:mediremind/features/medications/presentation/add_medicine_screen.dart';
import 'package:mediremind/features/medications/presentation/widgets/dose_card.dart';

/// Medi loops forever, so pumpAndSettle would never finish: pump a fixed time.
Future<void> settle(WidgetTester tester) => tester.pump(const Duration(milliseconds: 600));

Widget wrap(Widget child) => ProviderScope(child: MaterialApp(home: Scaffold(body: child)));

final napa = Medication(
  id: 'm1',
  name: 'Napa',
  strength: '500 mg',
  form: MedicineForm.tablet,
  times: const [DoseTime(8, 0)],
  startDate: DateTime(2026, 11, 1),
);

void main() {
  group('DoseCard', () {
    final pending = DoseLog(id: 'd', medId: 'm1', scheduledAt: DateTime(2026, 11, 4, 8));

    testWidgets('shows name and calls onTaken', (tester) async {
      var tapped = false;
      await tester.pumpWidget(wrap(DoseCard(
        medication: napa,
        log: pending,
        isMissed: false,
        onTaken: () => tapped = true,
      )));

      expect(find.text('Napa'), findsOneWidget);
      expect(find.text('500 mg · 1 tablet'), findsOneWidget);
      await tester.tap(find.byKey(const Key('dose_taken_button')));
      expect(tapped, isTrue);
    });

    testWidgets('shows Missed label for an overdue dose', (tester) async {
      await tester.pumpWidget(wrap(DoseCard(medication: napa, log: pending, isMissed: true)));
      expect(find.text('Missed'), findsOneWidget);
    });

    testWidgets('hides buttons once taken', (tester) async {
      await tester.pumpWidget(wrap(DoseCard(
        medication: napa,
        log: pending.copyWith(status: DoseStatus.taken),
        isMissed: false,
      )));
      expect(find.byKey(const Key('dose_taken_button')), findsNothing);
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
    });

    testWidgets('warns when stock is running low', (tester) async {
      // napa has no stock set (0), so it is out of stock.
      await tester.pumpWidget(wrap(DoseCard(medication: napa, log: pending, isMissed: false)));
      expect(find.byKey(const Key('refill_warning')), findsOneWidget);
      expect(find.text('Out of stock'), findsOneWidget);
    });

    testWidgets('no refill warning with enough stock', (tester) async {
      await tester.pumpWidget(wrap(DoseCard(
        medication: napa.copyWith(stockCount: 30),
        log: pending,
        isMissed: false,
      )));
      expect(find.byKey(const Key('refill_warning')), findsNothing);
    });

    testWidgets('tapping the card opens details', (tester) async {
      var opened = false;
      await tester.pumpWidget(wrap(DoseCard(
        medication: napa,
        log: pending,
        isMissed: false,
        onOpen: () => opened = true,
      )));
      await tester.tap(find.text('Napa'));
      expect(opened, isTrue);
    });

    testWidgets('Taken button meets the 48dp tap target', (tester) async {
      await tester.pumpWidget(wrap(DoseCard(medication: napa, log: pending, isMissed: false)));
      final size = tester.getSize(find.byKey(const Key('dose_taken_button')));
      expect(size.height, greaterThanOrEqualTo(48));
    });
  });

  testWidgets('EmptyView shows its title', (tester) async {
    await tester.pumpWidget(wrap(const EmptyView(icon: Icons.medication, title: 'No medicines yet')));
    expect(find.text('No medicines yet'), findsOneWidget);
  });

  group('AddMedicineScreen', () {
    Widget screen() => const ProviderScope(child: MaterialApp(home: AddMedicineScreen()));

    // The form is a long scrolling list and Flutter only builds what is on
    // screen, so give these tests a tall screen that fits every step.
    void tallScreen(WidgetTester tester) {
      tester.view.physicalSize = const Size(800, 3200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
    }

    testWidgets('asks for a name and at least one time', (tester) async {
      tallScreen(tester);
      await tester.pumpWidget(screen());
      await tester.tap(find.byKey(const Key('save_medicine')));
      await tester.pump();

      expect(find.text('Medicine name is required'), findsOneWidget);
      expect(find.text('Pick at least one time'), findsOneWidget);
    });

    testWidgets('offers to scan the medicine box', (tester) async {
      tallScreen(tester);
      await tester.pumpWidget(screen());
      await settle(tester);
      expect(find.byKey(const Key('scan_medicine')), findsOneWidget);
      expect(find.text('Scan the medicine box'), findsOneWidget);
    });

    testWidgets('picking a preset time clears the time error', (tester) async {
      tallScreen(tester);
      await tester.pumpWidget(screen());
      await tester.tap(find.byKey(const Key('save_medicine')));
      await tester.pump();
      expect(find.text('Pick at least one time'), findsOneWidget);

      await tester.ensureVisible(find.text('Morning'));
      await settle(tester);
      await tester.tap(find.text('Morning'));
      await settle(tester);
      expect(find.text('Pick at least one time'), findsNothing);
    });

    testWidgets('edit mode is pre-filled with the medicine', (tester) async {
      tallScreen(tester);
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          home: AddMedicineScreen(
            medication: napa.copyWith(stockCount: 12),
          ),
        ),
      ));
      await settle(tester);
      expect(find.text('Edit medicine'), findsOneWidget);
      expect(find.text('Save changes'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, 'Napa'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, '500 mg'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, '12'), findsOneWidget);
      // napa is taken at 08:00, the Morning preset, so saving needs no new time.
      await tester.tap(find.byKey(const Key('save_medicine')));
      await tester.pump();
      expect(find.text('Pick at least one time'), findsNothing);
    });

    testWidgets('stock must be a number', (tester) async {
      tallScreen(tester);
      await tester.pumpWidget(screen());
      await tester.ensureVisible(find.byKey(const Key('med_stock')));
      await tester.enterText(find.byKey(const Key('med_stock')), '');
      await tester.tap(find.byKey(const Key('save_medicine')));
      await settle(tester);
      expect(find.text('Enter a number'), findsOneWidget);
    });
  });

  group('MediBuddy', () {
    for (final mood in BuddyMood.values) {
      testWidgets('draws the ${mood.name} mood', (tester) async {
        await tester.pumpWidget(wrap(MediBuddy(mood: mood, size: 120)));
        await settle(tester);
        expect(find.byType(MediBuddy), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('holds still when the system asks to reduce motion', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: Scaffold(body: MediBuddy()),
        ),
      ));
      // Nothing is animating, so this settles immediately.
      await tester.pumpAndSettle();
      expect(find.byType(MediBuddy), findsOneWidget);
    });
  });

  testWidgets('LoginScreen validates empty fields without calling Firebase', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: MaterialApp(home: LoginScreen())));
    // The new hero header pushes the button down; scroll it into view first.
    await tester.ensureVisible(find.byKey(const Key('login_submit')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('login_submit')));
    await tester.pump();

    expect(find.text('Please enter your email'), findsOneWidget);
    expect(find.text('Please enter your password'), findsOneWidget);
  });
}
