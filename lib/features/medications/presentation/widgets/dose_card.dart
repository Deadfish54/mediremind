import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/app_theme.dart';
import '../../domain/dose_log.dart';
import '../../domain/medication.dart';
import '../medicine_labels.dart';

/// One dose on the Today screen. The "Taken" button is the biggest target
/// on the card, per the proposal's elderly-friendly design rules. Tapping
/// anywhere else on the card opens the medicine's details ([onOpen]).
class DoseCard extends StatelessWidget {
  const DoseCard({
    super.key,
    required this.medication,
    required this.log,
    required this.isMissed,
    this.onTaken,
    this.onSkip,
    this.onOpen,
  });

  final Medication medication;
  final DoseLog log;
  final bool isMissed;
  final VoidCallback? onTaken;
  final VoidCallback? onSkip;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final time = DateFormat.jm().format(log.scheduledAt);
    final taken = log.status == DoseStatus.taken;
    final skipped = log.status == DoseStatus.skipped;
    final missed = isMissed && !taken && !skipped;
    final detail = MedicineLabels.detail(medication);
    final refill = MedicineLabels.refillWarning(medication);

    final accent = taken
        ? AppTheme.leaf
        : missed
            ? AppTheme.coral
            : skipped
                ? scheme.outline
                : scheme.primary;

    final statusLabel = missed
        ? 'Missed'
        : taken
            ? (log.takenAt != null ? 'Taken at ${DateFormat.jm().format(log.takenAt!)}' : 'Taken')
            : skipped
                ? 'Skipped'
                : null;

    final radius = BorderRadius.circular(AppTheme.radius);

    // Many elderly users set large system text; above ~130% the side
    // buttons would squeeze the details, so they move below instead.
    final largeText = MediaQuery.textScalerOf(context).scale(16) > 16 * 1.3;
    final showActions = !taken && !skipped;
    final takenButton = FilledButton.icon(
      key: const Key('dose_taken_button'),
      style: FilledButton.styleFrom(
        minimumSize: const Size(112, 52),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        backgroundColor: missed ? AppTheme.coral : null,
      ),
      onPressed: onTaken,
      icon: const Icon(Icons.check_rounded),
      label: const Text('Taken'),
    );
    final skipButton = TextButton(onPressed: onSkip, child: const Text('Skip'));

    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      decoration: BoxDecoration(
        // Opaque green tint (blended onto the card colour), so the page
        // backdrop does not show through taken cards.
        color: taken
            ? Color.alphaBlend(
                AppTheme.leaf.withValues(alpha: scheme.brightness == Brightness.dark ? 0.15 : 0.07),
                theme.cardTheme.color ?? scheme.surface,
              )
            : theme.cardTheme.color,
        borderRadius: radius,
        border: Border.all(
          color: missed ? AppTheme.coral : scheme.outlineVariant.withValues(alpha: 0.5),
          width: missed ? 1.5 : 1,
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: const Key('dose_card_open'),
          onTap: onOpen,
          borderRadius: radius,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _MedicineAvatar(form: medication.form, color: accent, faded: skipped),
                    const SizedBox(width: 14),
                    Expanded(
                      // One clear sentence for screen readers instead of fragments.
                      child: Semantics(
                        label: [
                          medication.name,
                          detail,
                          'at $time',
                          if (statusLabel != null) statusLabel,
                          if (refill != null) refill,
                        ].join(', '),
                        onTapHint: onOpen == null ? null : 'show details',
                        excludeSemantics: true,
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
                              detail,
                              style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                              maxLines: 2, // never hide how many to take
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
                                if (statusLabel != null) _StatusPill(label: statusLabel, color: accent),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (taken)
                      Semantics(
                        label: 'Taken',
                        child: const Icon(Icons.check_circle, size: 40, color: AppTheme.leaf),
                      )
                    else if (showActions && !largeText)
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [takenButton, skipButton],
                      ),
                  ],
                ),
                // With large system text the buttons get their own row, so
                // the medicine details keep the full card width.
                if (showActions && largeText) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(child: takenButton),
                      const SizedBox(width: 8),
                      skipButton,
                    ],
                  ),
                ],
                if (refill != null && !skipped) ...[
                  const SizedBox(height: 12),
                  _RefillStrip(key: const Key('refill_warning'), label: refill),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MedicineAvatar extends StatelessWidget {
  const _MedicineAvatar({required this.form, required this.color, this.faded = false});

  final MedicineForm form;
  final Color color;
  final bool faded;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        color: color.withValues(alpha: faded ? 0.08 : 0.14),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Icon(MedicineLabels.icon(form), size: 30, color: color.withValues(alpha: faded ? 0.5 : 1)),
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

/// Full-width amber strip at the bottom of a card: "Refill soon · 3 days left".
class _RefillStrip extends StatelessWidget {
  const _RefillStrip({super.key, required this.label});
  final String label;

  static const _amber = Color(0xFFB45309); // amber-700: readable on white

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fg = dark ? const Color(0xFFFBBF24) : _amber;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: fg.withValues(alpha: dark ? 0.14 : 0.10),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.inventory_2_rounded, size: 18, color: fg),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 15),
            ),
          ),
        ],
      ),
    );
  }
}
