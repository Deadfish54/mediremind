import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/app_theme.dart';
import '../../domain/dose_log.dart';
import '../../domain/medication.dart';

/// One dose on the Today screen. The "Taken" button is the biggest target
/// on the card, per the proposal's elderly-friendly design rules.
class DoseCard extends StatelessWidget {
  const DoseCard({
    super.key,
    required this.medication,
    required this.log,
    required this.isMissed,
    this.onTaken,
    this.onSkip,
  });

  final Medication medication;
  final DoseLog log;
  final bool isMissed;
  final VoidCallback? onTaken;
  final VoidCallback? onSkip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final time = DateFormat.jm().format(log.scheduledAt);
    final taken = log.status == DoseStatus.taken;
    final skipped = log.status == DoseStatus.skipped;
    final missed = isMissed && !taken && !skipped;

    final accent = taken
        ? AppTheme.leaf
        : missed
            ? AppTheme.coral
            : skipped
                ? scheme.outline
                : scheme.primary;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      decoration: BoxDecoration(
        color: taken
            ? AppTheme.leaf.withValues(alpha: scheme.brightness == Brightness.dark ? 0.15 : 0.07)
            : theme.cardTheme.color,
        borderRadius: BorderRadius.circular(AppTheme.radius),
        border: Border.all(
          color: missed ? AppTheme.coral : scheme.outlineVariant.withValues(alpha: 0.5),
          width: missed ? 1.5 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            _MedicineAvatar(form: medication.form, color: accent, faded: skipped),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    medication.name,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      decoration: skipped ? TextDecoration.lineThrough : null,
                      color: skipped ? scheme.onSurfaceVariant : null,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _detail(medication),
                    style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.schedule_rounded, size: 18, color: scheme.onSurfaceVariant),
                          const SizedBox(width: 4),
                          Text(
                            time,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurface,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      if (missed || taken || skipped)
                        _StatusPill(
                          label: missed
                              ? 'Missed'
                              : taken
                                  ? (log.takenAt != null
                                      ? 'Taken at ${DateFormat.jm().format(log.takenAt!)}'
                                      : 'Taken')
                                  : 'Skipped',
                          color: accent,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (taken)
              Semantics(
                label: 'Taken',
                child: const Icon(Icons.check_circle, size: 40, color: AppTheme.leaf),
              )
            else if (!skipped)
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FilledButton.icon(
                    key: const Key('dose_taken_button'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(112, 52),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      backgroundColor: missed ? AppTheme.coral : null,
                    ),
                    onPressed: onTaken,
                    icon: const Icon(Icons.check_rounded),
                    label: const Text('Taken'),
                  ),
                  TextButton(onPressed: onSkip, child: const Text('Skip')),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// "500 mg · 1 tablet": strength plus how much to take each time.
String _detail(Medication m) {
  final n = m.unitsPerDose;
  final unit = switch (m.form) {
    MedicineForm.tablet => n == 1 ? 'tablet' : 'tablets',
    MedicineForm.capsule => n == 1 ? 'capsule' : 'capsules',
    MedicineForm.injection => n == 1 ? 'injection' : 'injections',
    MedicineForm.syrup || MedicineForm.drops || MedicineForm.other => n == 1 ? 'dose' : 'doses',
  };
  final amount = '$n $unit';
  final strength = m.strength.trim();
  return strength.isEmpty ? amount : '$strength · $amount';
}

class _MedicineAvatar extends StatelessWidget {
  const _MedicineAvatar({required this.form, required this.color, this.faded = false});

  final MedicineForm form;
  final Color color;
  final bool faded;

  IconData get _icon {
    switch (form) {
      case MedicineForm.tablet:
        return Icons.medication_rounded;
      case MedicineForm.capsule:
        return Icons.medication_outlined;
      case MedicineForm.syrup:
        return Icons.local_drink_rounded;
      case MedicineForm.injection:
        return Icons.vaccines_rounded;
      case MedicineForm.drops:
        return Icons.water_drop_rounded;
      case MedicineForm.other:
        return Icons.healing_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        color: color.withValues(alpha: faded ? 0.08 : 0.14),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Icon(_icon, size: 30, color: color.withValues(alpha: faded ? 0.5 : 1)),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 14),
      ),
    );
  }
}
