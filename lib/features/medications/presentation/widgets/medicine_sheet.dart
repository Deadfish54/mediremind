import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../domain/medication.dart';
import '../../domain/schedule_logic.dart';
import '../../medication_providers.dart';
import '../medicine_labels.dart';

/// Details for one medicine: schedule, amount, stock and dates, plus
/// "Stop this medicine" (a soft delete with confirmation and Undo).
Future<void> showMedicineSheet(BuildContext context, WidgetRef ref, String? uid, Medication med) {
  final messenger = ScaffoldMessenger.of(context);
  final repo = ref.read(medicationRepositoryProvider);

  Future<void> stop(BuildContext sheetContext) async {
    final scheme = Theme.of(sheetContext).colorScheme;
    final confirmed = await showDialog<bool>(
      context: sheetContext,
      builder: (dialogContext) => AlertDialog(
        icon: Icon(Icons.stop_circle_outlined, color: scheme.error),
        title: Text('Stop ${med.name}?'),
        content: const Text(
          'It will no longer appear in your daily list. Your history is kept.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            key: const Key('confirm_stop_medicine'),
            style: TextButton.styleFrom(foregroundColor: scheme.error),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Stop'),
          ),
        ],
      ),
    );
    if (confirmed != true || uid == null) return;
    if (sheetContext.mounted) Navigator.pop(sheetContext);

    void failed(Object e) {
      debugPrint('Medicine sheet: save failed: $e');
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Could not save that. Please try again.')));
    }

    repo.archiveMedication(uid, med.id).catchError(failed);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('${med.name} stopped'),
        duration: const Duration(seconds: 6),
        persist: false,
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => repo.restoreMedication(uid, med.id).catchError(failed),
        ),
      ));
  }

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) => _MedicineDetails(
      med: med,
      onStop: uid == null ? null : () => stop(sheetContext),
    ),
  );
}

class _MedicineDetails extends StatelessWidget {
  const _MedicineDetails({required this.med, this.onStop});

  final Medication med;
  final VoidCallback? onStop;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    String time(DoseTime t) => DateFormat.jm().format(DateTime(2000, 1, 1, t.hour, t.minute));
    String date(DateTime d) => DateFormat('EEE, d MMM yyyy').format(d);

    final days = ScheduleLogic.daysOfStockLeft(med);
    final refill = MedicineLabels.refillAdvice(med);
    final units = MedicineLabels.units(med.form).toLowerCase();
    final stock = '${med.stockCount} $units left'
        '${med.stockCount > 0 ? ' · about $days ${days == 1 ? 'day' : 'days'}' : ''}';
    final strength = med.strength.trim();

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Icon(MedicineLabels.icon(med.form), size: 32, color: scheme.primary),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(med.name, style: theme.textTheme.headlineSmall),
                      Text(
                        [if (strength.isNotEmpty) strength, MedicineLabels.form(med.form)].join(' · '),
                        style: theme.textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _InfoRow(
              icon: Icons.schedule_rounded,
              label: med.times.length == 1 ? 'Time' : 'Times',
              value: med.times.map(time).join(', '),
            ),
            _InfoRow(
              icon: Icons.medication_rounded,
              label: 'Each time',
              value: MedicineLabels.amount(med.form, med.unitsPerDose),
            ),
            _InfoRow(
              icon: Icons.inventory_2_rounded,
              label: 'Stock',
              value: stock,
              warning: refill,
            ),
            _InfoRow(icon: Icons.event_rounded, label: 'Started', value: date(med.startDate)),
            _InfoRow(
              icon: Icons.event_available_rounded,
              label: 'Ends',
              value: med.endDate == null ? 'No end date' : date(med.endDate!),
            ),
            if (onStop != null) ...[
              const SizedBox(height: 20),
              OutlinedButton.icon(
                key: const Key('stop_medicine'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: scheme.error,
                  side: BorderSide(color: scheme.error.withValues(alpha: 0.5)),
                ),
                onPressed: onStop,
                icon: const Icon(Icons.stop_circle_outlined),
                label: const Text('Stop this medicine'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.label, required this.value, this.warning});

  final IconData icon;
  final String label;
  final String value;
  final String? warning;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    const amber = Color(0xFFB45309);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: warning != null ? amber : scheme.onSurfaceVariant),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                  Text(value, style: theme.textTheme.titleMedium),
                  if (warning != null)
                    Text(
                      warning!,
                      style: theme.textTheme.bodyMedium?.copyWith(color: amber, fontWeight: FontWeight.w700),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
