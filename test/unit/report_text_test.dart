import 'package:flutter_test/flutter_test.dart';
import 'package:mediremind/features/medications/domain/dose_log.dart';
import 'package:mediremind/features/medications/domain/medication.dart';
import 'package:mediremind/features/reports/domain/adherence_report.dart';
import 'package:mediremind/features/reports/domain/report_text.dart';

void main() {
  final now = DateTime(2026, 12, 2, 13, 0);
  final napa = Medication(
    id: 'a',
    name: 'Napa',
    strength: '500 mg',
    form: MedicineForm.tablet,
    times: const [DoseTime(8, 0), DoseTime(20, 0)],
    startDate: DateTime(2026, 11, 1),
  );
  final seclo = Medication(
    id: 'b',
    name: 'Seclo',
    strength: '',
    form: MedicineForm.capsule,
    times: const [DoseTime(7, 30)],
    startDate: DateTime(2026, 11, 1),
    active: false,
    stoppedAt: DateTime(2026, 12, 2),
  );

  DoseLog taken(String id, DateTime at) =>
      DoseLog(id: DoseLog.idFor(id, at), medId: id, scheduledAt: at, status: DoseStatus.taken);

  AdherenceReport report() => AdherenceReport.build(
        meds: [napa, seclo],
        logs: [
          taken('a', DateTime(2026, 12, 1, 8)),
          taken('a', DateTime(2026, 12, 1, 20)),
          taken('a', DateTime(2026, 12, 2, 8)),
        ],
        now: now,
        dayCount: 2,
      );

  test('reads like a short letter to the doctor', () {
    final (:subject, :text) = ReportText.build(report: report(), patientName: ' Rahima Begum ', now: now);
    expect(subject, 'Medicine report for Rahima Begum, 1 Dec to 2 Dec 2026');
    final lines = text.split('\n');
    expect(lines.take(5), [
      'Medicine report for Rahima Begum',
      '1 Dec to 2 Dec 2026 (2 days)',
      '',
      'Doses taken: 3 of 4 (75%)',
      'Missed: 1 · Skipped: 0',
    ]);
    expect(text, contains('Medicines\n• Seclo: 1 capsule at 7:30 AM (stopped). Taken 0 of 1 (0%).\n'));
    expect(text, contains('• Napa 500 mg: 1 tablet at 8:00 AM, 8:00 PM. Taken 3 of 3 (100%).'));
    expect(text, contains('Missed doses\n• Tue 1 Dec, 7:30 AM: Seclo\n'));
    expect(lines.last, 'As recorded in the MediRemind app on 2 Dec 2026, 1:00 PM.');
  });

  test('works without a name, and counts the missed doses it does not list', () {
    final many = AdherenceReport.build(meds: [napa], logs: const [], now: now, dayCount: 7);
    final (:subject, :text) = ReportText.build(report: many, patientName: null, now: now);
    expect(subject, startsWith('Medicine report, 26 Nov'));
    expect(text, startsWith('Medicine report\n'));
    expect('• '.allMatches(text.split('Missed doses').last).length, ReportText.maxMissed + 1);
    expect(text, contains('• and 3 more'));
  });
}
