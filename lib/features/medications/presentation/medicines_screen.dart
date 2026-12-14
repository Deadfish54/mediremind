import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/day_part.dart';
import '../../../core/widgets/brand_page.dart';
import '../../../core/widgets/medi_buddy.dart';
import '../../../core/widgets/state_views.dart';
import '../../auth/auth_providers.dart';
import '../domain/medication.dart';
import '../domain/schedule_logic.dart';
import '../medication_providers.dart';
import 'medicine_labels.dart';
import 'widgets/medicine_sheet.dart';
import 'widgets/refill_strip.dart';

/// Every medicine in one place, whether or not it is due today. Those that
/// need a refill come first; courses that have ended are kept apart.
class MedicinesScreen extends ConsumerWidget {
  const MedicinesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final medsAsync = ref.watch(medicationsProvider);
    final today = ref.watch(todayProvider);
    final part = DayPart.of(ref.watch(nowProvider));
    final uid = ref.watch(authStateProvider).valueOrNull?.uid;

    final meds = [...medsAsync.valueOrNull ?? const <Medication>[]];
    bool ended(Medication m) => m.endDate != null && DateUtils.dateOnly(m.endDate!).isBefore(today);
    int rank(Medication m) => ScheduleLogic.needsRefill(m) ? 0 : 1;
    meds.sort((a, b) {
      final byRefill = rank(a) - rank(b);
      return byRefill != 0 ? byRefill : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    final current = meds.where((m) => !ended(m)).toList();
    final finished = meds.where(ended).toList();
    final refills = current.where(ScheduleLogic.needsRefill).length;

    Widget list(List<Medication> items, double side, {bool faded = false}) => SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: side),
          sliver: SliverList.separated(
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, i) => _MedicineCard(
              med: items[i],
              today: today,
              finished: faded,
              onOpen: () => showMedicineSheet(context, ref, uid, items[i]),
            ),
          ),
        );

    return BrandPage(
      part: part,
      header: (side) => BrandTitle(
        part: part,
        side: side,
        title: 'Medicines',
        subtitle: switch ((current.length, refills)) {
          (0, _) => 'Everything you take, in one place.',
          (final n, 0) => '$n ${n == 1 ? 'medicine' : 'medicines'}, all in stock',
          (final n, final r) =>
            '$n ${n == 1 ? 'medicine' : 'medicines'}, $r ${r == 1 ? 'needs' : 'need'} a refill',
        },
      ),
      slivers: (side) => medsAsync.when(
        loading: () => const [SliverFillRemaining(hasScrollBody: false, child: LoadingView())],
        error: (e, st) {
          debugPrint('Medicines: failed to load: $e\n$st');
          return [
            SliverFillRemaining(
              hasScrollBody: false,
              child: ErrorView(
                message: 'We could not load your medicines. '
                    'Check your internet connection and try again.',
                onRetry: () => ref.invalidate(medicationsProvider),
              ),
            ),
          ];
        },
        data: (_) => [
          if (meds.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: EmptyView(
                icon: Icons.medication_outlined,
                title: 'No medicines yet',
                subtitle: 'Add your first medicine and we will remind you on time.',
                illustration: const MediBuddy(size: 130),
                action: FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size(240, 56)),
                  onPressed: () => context.push(AppRoutes.addMedicine),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Add a medicine'),
                ),
              ),
            )
          else ...[
            const SliverToBoxAdapter(child: SizedBox(height: 20)),
            list(current, side),
            if (finished.isNotEmpty) ...[
              SliverPadding(
                padding: EdgeInsets.fromLTRB(side, 28, side, 12),
                sliver: SliverToBoxAdapter(
                  child: Semantics(
                    header: true,
                    child: Text('Finished', style: Theme.of(context).textTheme.titleLarge),
                  ),
                ),
              ),
              list(finished, side, faded: true),
            ],
            const SliverToBoxAdapter(child: SizedBox(height: 110)),
          ],
        ],
      ),
    );
  }
}

class _MedicineCard extends StatelessWidget {
  const _MedicineCard({
    required this.med,
    required this.today,
    required this.finished,
    required this.onOpen,
  });

  final Medication med;
  final DateTime today;
  final bool finished;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = finished ? scheme.outline : scheme.primary;
    final refill = finished ? null : MedicineLabels.refillWarning(med);
    final days = ScheduleLogic.daysOfStockLeft(med);
    final units = MedicineLabels.units(med.form).toLowerCase();
    final date = DateFormat('d MMM yyyy');

    final period = finished
        ? 'Ended ${date.format(med.endDate!)}'
        : med.startDate.isAfter(today)
            ? 'Starts ${date.format(med.startDate)}'
            : med.endDate != null
                ? 'Until ${date.format(med.endDate!)}'
                : null;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTheme.radius),
        boxShadow: AppTheme.cardShadow(theme.brightness),
      ),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Icon(MedicineLabels.icon(med.form), size: 28, color: color),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            med.name,
                            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            MedicineLabels.detail(med),
                            style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
                  ],
                ),
                if (!finished) ...[
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final t in med.times)
                        _Pill(
                          icon: Icons.schedule_rounded,
                          label: DateFormat.jm().format(DateTime(2000, 1, 1, t.hour, t.minute)),
                        ),
                    ],
                  ),
                ],
                if (refill != null) ...[
                  const SizedBox(height: 12),
                  RefillStrip(label: refill),
                ],
                if (period != null || (refill == null && !finished)) ...[
                  const SizedBox(height: 10),
                  Text(
                    [
                      if (refill == null && !finished)
                        '${med.stockCount} $units left, about $days ${days == 1 ? 'day' : 'days'}',
                      if (period != null) period,
                    ].join(' · '),
                    style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17, color: scheme.primary),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: scheme.onSurface),
            ),
          ),
        ],
      ),
    );
  }
}
