import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../medications/medication_providers.dart';
import 'data/report_sharer.dart';
import 'domain/adherence_report.dart';

final reportSharerProvider = Provider<ReportSharer>((ref) => const ReportSharer());

/// The report for the last N days. Waits for both medicines and logs, so
/// doses never flash as missed while the logs are still loading.
final adherenceReportProvider = Provider.family<AsyncValue<AdherenceReport>, int>((ref, dayCount) {
  final meds = ref.watch(allMedicationsProvider);
  final logs = ref.watch(reportLogsProvider);
  final now = ref.watch(nowProvider);
  return meds.when(
    loading: () => const AsyncLoading(),
    error: AsyncError.new,
    data: (meds) => logs.whenData(
      (logs) => AdherenceReport.build(
        meds: meds,
        // Firestore returns the longest range; the report keeps its own days.
        logs: logs,
        now: now,
        dayCount: dayCount,
      ),
    ),
  );
});
