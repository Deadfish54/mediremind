import 'package:intl/intl.dart';

import '../../medications/presentation/medicine_labels.dart';
import 'adherence_report.dart';

/// The report as plain text, to send to a doctor or family by WhatsApp,
/// SMS or email. Plain text, because every app can take it.
class ReportText {
  ReportText._();

  /// Missed doses listed one by one; the rest are counted.
  static const maxMissed = 10;

  static ({String subject, String text}) build({
    required AdherenceReport report,
    required String? patientName,
    required DateTime now,
  }) {
    final name = (patientName ?? '').trim();
    final first = report.days.first.date;
    final last = report.days.last.date;
    final range = '${DateFormat('d MMM').format(first)} to ${DateFormat('d MMM yyyy').format(last)}';
    final c = report.total;
    String time(DateTime d) => DateFormat.jm().format(d);

    final out = StringBuffer()
      ..writeln(name.isEmpty ? 'Medicine report' : 'Medicine report for $name')
      ..writeln('$range (${report.days.length} days)')
      ..writeln()
      ..writeln('Doses taken: ${c.taken} of ${c.due}${c.percent == null ? '' : ' (${c.percent}%)'}')
      ..writeln('Missed: ${c.missed} · Skipped: ${c.skipped}');

    if (report.medicines.isNotEmpty) {
      out
        ..writeln()
        ..writeln('Medicines');
      for (final m in report.medicines) {
        final med = m.medication;
        final strength = med.strength.trim();
        final times = med.times.map((t) => time(DateTime(2000, 1, 1, t.hour, t.minute))).join(', ');
        out.writeln([
          '• ${med.name}${strength.isEmpty ? '' : ' $strength'}: '
              '${MedicineLabels.amount(med.form, med.unitsPerDose)} at $times'
              '${med.active ? '' : ' (stopped)'}.',
          'Taken ${m.count.taken} of ${m.count.due} (${m.count.percent}%).',
        ].join(' '));
      }
    }

    if (report.missed.isNotEmpty) {
      out
        ..writeln()
        ..writeln('Missed doses');
      for (final m in report.missed.take(maxMissed)) {
        out.writeln('• ${DateFormat('EEE d MMM').format(m.scheduledAt)}, ${time(m.scheduledAt)}: '
            '${m.medication.name}');
      }
      final more = report.missed.length - maxMissed;
      if (more > 0) out.writeln('• and $more more');
    }

    out
      ..writeln()
      ..write('As recorded in the MediRemind app on '
          '${DateFormat('d MMM yyyy').format(now)}, ${time(now)}.');

    return (
      subject: name.isEmpty ? 'Medicine report, $range' : 'Medicine report for $name, $range',
      text: out.toString(),
    );
  }
}
