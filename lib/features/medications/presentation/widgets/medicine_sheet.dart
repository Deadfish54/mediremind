import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/router/app_router.dart';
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

  Future<void> updateStock(BuildContext sheetContext) async {
    final count = await showDialog<int>(
      context: sheetContext,
      builder: (_) => _StockDialog(med: med),
    );
    if (count == null || uid == null) return;
    if (sheetContext.mounted) Navigator.pop(sheetContext);
    repo.updateStock(uid, med.id, count).catchError((Object e) {
      debugPrint('Medicine sheet: stock update failed: $e');
      messenger.showSnackBar(const SnackBar(content: Text('Could not save that. Please try again.')));
    });
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('${med.name}: $count ${MedicineLabels.units(med.form).toLowerCase()} left'),
      ));
  }

  void edit(BuildContext sheetContext) {
    Navigator.pop(sheetContext);
    context.push(AppRoutes.editMedicine, extra: med);
  }

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) => _MedicineDetails(
      med: med,
      onUpdateStock: uid == null ? null : () => updateStock(sheetContext),
      onEdit: uid == null ? null : () => edit(sheetContext),
      onStop: uid == null ? null : () => stop(sheetContext),
    ),
  );
}

class _MedicineDetails extends StatelessWidget {
  const _MedicineDetails({required this.med, this.onUpdateStock, this.onEdit, this.onStop});

  final Medication med;
  final VoidCallback? onUpdateStock;
  final VoidCallback? onEdit;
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
            const SizedBox(height: 20),
            // Most common action first, the destructive one last and quietest.
            if (onUpdateStock != null)
              FilledButton.tonalIcon(
                key: const Key('update_stock'),
                onPressed: onUpdateStock,
                icon: const Icon(Icons.add_shopping_cart_rounded),
                label: const Text('Update stock'),
              ),
            if (onEdit != null) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                key: const Key('edit_medicine'),
                onPressed: onEdit,
                icon: const Icon(Icons.edit_rounded),
                label: const Text('Edit medicine'),
              ),
            ],
            if (onStop != null) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                key: const Key('stop_medicine'),
                style: TextButton.styleFrom(
                  foregroundColor: scheme.error,
                  minimumSize: const Size.fromHeight(52),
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

/// "How many do you have now?" with quick +10 / +30 for a new strip or box.
class _StockDialog extends StatefulWidget {
  const _StockDialog({required this.med});
  final Medication med;

  @override
  State<_StockDialog> createState() => _StockDialogState();
}

class _StockDialogState extends State<_StockDialog> {
  late final _count = TextEditingController(text: '${widget.med.stockCount}');
  String? _error;

  @override
  void dispose() {
    _count.dispose();
    super.dispose();
  }

  void _add(int n) {
    final now = int.tryParse(_count.text.trim()) ?? 0;
    setState(() {
      _count.text = '${now + n}';
      _error = null;
    });
  }

  void _save() {
    final n = int.tryParse(_count.text.trim());
    if (n == null) return setState(() => _error = 'Enter a number');
    if (n > 10000) return setState(() => _error = 'That looks too high');
    Navigator.pop(context, n);
  }

  @override
  Widget build(BuildContext context) {
    final units = MedicineLabels.units(widget.med.form);
    return AlertDialog(
      icon: Icon(Icons.inventory_2_rounded, color: Theme.of(context).colorScheme.primary),
      title: const Text('Update stock'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('How many ${units.toLowerCase()} of ${widget.med.name} do you have now?'),
          const SizedBox(height: 16),
          TextField(
            key: const Key('stock_field'),
            controller: _count,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(labelText: '$units left', errorText: _error),
            onSubmitted: (_) => _save(),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              for (final n in const [10, 30])
                ActionChip(
                  avatar: const Icon(Icons.add_rounded, size: 18),
                  label: Text('$n'),
                  onPressed: () => _add(n),
                ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        TextButton(key: const Key('save_stock'), onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
