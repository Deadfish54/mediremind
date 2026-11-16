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

final medicationsProvider = StreamProvider<List<Medication>>((ref) {
  final uid = ref.watch(_uidProvider);
  if (uid == null) return const Stream.empty();
  return ref.watch(medicationRepositoryProvider).watchMedications(uid);
});

final _todayLogsProvider = StreamProvider<List<DoseLog>>((ref) {
  final uid = ref.watch(_uidProvider);
  if (uid == null) return const Stream.empty();
  return ref.watch(medicationRepositoryProvider).watchLogsForDay(uid, DateTime.now());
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
  final logsAsync = ref.watch(_todayLogsProvider);

  return medsAsync.whenData((meds) {
    final saved = {for (final l in logsAsync.valueOrNull ?? const <DoseLog>[]) l.id: l};
    final byId = {for (final m in meds) m.id: m};
    return [
      for (final scheduled in ScheduleLogic.dosesForDay(meds, DateTime.now()))
        TodayDose(byId[scheduled.medId]!, saved[scheduled.id] ?? scheduled),
    ];
  });
});
