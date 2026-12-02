import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_providers.dart';
import 'data/medication_repository.dart';
import 'domain/dose_log.dart';
import 'domain/medication.dart';
import 'domain/schedule_logic.dart';

final medicationRepositoryProvider = Provider<MedicationRepository>(
  (ref) => MedicationRepository(ref.watch(firestoreProvider)),
);

final _uidProvider = Provider<String?>((ref) => ref.watch(authStateProvider).valueOrNull?.uid);

/// Ticks every 30 seconds so time-based UI (missed labels, the next dose,
/// the greeting) stays current while the app is left open, as elderly
/// users often do. Tests can override it with a fixed time.
final clockProvider = StreamProvider<DateTime>((ref) {
  return Stream<DateTime>.periodic(const Duration(seconds: 30), (_) => DateTime.now());
});

/// The current time: the latest clock tick, or now before the first tick.
final nowProvider = Provider<DateTime>((ref) => ref.watch(clockProvider).valueOrNull ?? DateTime.now());

/// Today's date (midnight). Riverpod only notifies when the value changes,
/// so day-scoped streams below re-subscribe exactly once, at midnight.
final todayProvider = Provider<DateTime>((ref) {
  final now = ref.watch(nowProvider);
  return DateTime(now.year, now.month, now.day);
});

final medicationsProvider = StreamProvider<List<Medication>>((ref) {
  final uid = ref.watch(_uidProvider);
  if (uid == null) return const Stream.empty();
  return ref.watch(medicationRepositoryProvider).watchMedications(uid);
});

final todayLogsProvider = StreamProvider<List<DoseLog>>((ref) {
  final uid = ref.watch(_uidProvider);
  if (uid == null) return const Stream.empty();
  return ref.watch(medicationRepositoryProvider).watchLogsForDay(uid, ref.watch(todayProvider));
});

/// Every medicine, stopped ones too, for reports.
final allMedicationsProvider = StreamProvider<List<Medication>>((ref) {
  final uid = ref.watch(_uidProvider);
  if (uid == null) return const Stream.empty();
  return ref.watch(medicationRepositoryProvider).watchAllMedications(uid);
});

/// How far back reports go, including today.
const reportDays = 30;

/// Dose logs of the last [reportDays] days.
final reportLogsProvider = StreamProvider<List<DoseLog>>((ref) {
  final uid = ref.watch(_uidProvider);
  if (uid == null) return const Stream.empty();
  final today = ref.watch(todayProvider);
  return ref.watch(medicationRepositoryProvider).watchLogsBetween(
        uid,
        DateTime(today.year, today.month, today.day - (reportDays - 1)),
        DateTime(today.year, today.month, today.day + 1),
      );
});

/// One row on the Today screen: the medicine plus this dose's current state.
class TodayDose {
  const TodayDose(this.medication, this.log);
  final Medication medication;
  final DoseLog log;
}

/// Combines the schedule with saved logs: a saved log overrides the generated
/// pending one, so taken/skipped doses show correctly.
final todayDosesProvider = Provider<AsyncValue<List<TodayDose>>>((ref) {
  final medsAsync = ref.watch(medicationsProvider);
  final logsAsync = ref.watch(todayLogsProvider);
  final today = ref.watch(todayProvider);

  return medsAsync.whenData((meds) {
    final saved = {for (final l in logsAsync.valueOrNull ?? const <DoseLog>[]) l.id: l};
    final byId = {for (final m in meds) m.id: m};
    return [
      for (final scheduled in ScheduleLogic.dosesForDay(meds, today))
        TodayDose(byId[scheduled.medId]!, saved[scheduled.id] ?? scheduled),
    ];
  });
});
