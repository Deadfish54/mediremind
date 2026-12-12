import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/day_part.dart';
import '../../../core/widgets/brand_page.dart';
import '../../../core/widgets/medi_buddy.dart';
import '../../../core/widgets/state_views.dart';
import '../../auth/auth_providers.dart';
import '../../medications/medication_providers.dart';
import '../domain/adherence_report.dart';
import '../domain/report_text.dart';
import '../report_providers.dart';
import 'day_bars.dart';

/// How well the doses were taken over the last 7 or 30 days: for the
/// patient, and to show a doctor or family.
class ReportScreen extends ConsumerStatefulWidget {
  const ReportScreen({super.key});

  @override
  ConsumerState<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends ConsumerState<ReportScreen> {
  int _days = 7;

  /// Days back from today; null until a day is tapped.
  int? _selectedBack;

  /// Opens the share sheet; where that is not possible, copies the report.
  Future<void> _share(AdherenceReport report) async {
    final messenger = ScaffoldMessenger.of(context);
    final sharer = ref.read(reportSharerProvider);
    final (:subject, :text) = ReportText.build(
      report: report,
      patientName: ref.read(authStateProvider).valueOrNull?.displayName,
      now: ref.read(nowProvider),
    );
    var shared = false;
    try {
      shared = await sharer.share(subject: subject, text: text);
    } catch (e, st) {
      debugPrint('Report: share failed: $e\n$st');
    }
    if (shared) return;
    await sharer.copy(text);
    messenger.showSnackBar(const SnackBar(
      content: Text('Report copied. Paste it into a message to your doctor.'),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final part = DayPart.of(ref.watch(nowProvider));
    final reportAsync = ref.watch(adherenceReportProvider(_days));

    return BrandPage(
      part: part,
      header: (side) => BrandTitle(
        part: part,
        side: side,
        title: 'Report',
        subtitle: 'How your doses are going',
      ),
      slivers: (side) => reportAsync.when(
        loading: () => const [SliverFillRemaining(hasScrollBody: false, child: LoadingView())],
        error: (e, st) {
          debugPrint('Report: failed to load: $e\n$st');
          return [
            SliverFillRemaining(
              hasScrollBody: false,
              child: ErrorView(
                message: 'We could not load your report. '
                    'Check your internet connection and try again.',
                onRetry: () => ref
                  ..invalidate(allMedicationsProvider)
                  ..invalidate(reportLogsProvider),
              ),
            ),
          ];
        },
        data: (report) => [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(side, 20, side, 32),
            sliver: SliverList.list(
              children: [
                _RangePicker(
                  days: _days,
                  onChanged: (d) => setState(() {
                    _days = d;
                    _selectedBack = null;
                  }),
                ),
                const SizedBox(height: 16),
                if (report.total.due == 0)
                  const SectionCard(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: EmptyView(
                      icon: Icons.insert_chart_outlined_rounded,
                      title: 'Nothing to report yet',
                      subtitle: 'Once your first dose is due, your progress shows here.',
                      illustration: MediBuddy(size: 110),
                    ),
                  )
                else ...[
                  _Summary(report: report, days: _days, onShare: () => _share(report)),
                  const SizedBox(height: 16),
                  _DailyCard(
                    report: report,
                    selectedBack: _selectedBack ?? 0,
                    onSelect: (back) => setState(() => _selectedBack = back),
                  ),
                  const SizedBox(height: 16),
                  _MedicinesCard(report: report),
                  const SizedBox(height: 16),
                  _MissedCard(report: report),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RangePicker extends StatelessWidget {
  const _RangePicker({required this.days, required this.onChanged});

  final int days;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SegmentedButton<int>(
      key: const Key('report_range'),
      showSelectedIcon: false,
      style: SegmentedButton.styleFrom(
        backgroundColor: Theme.of(context).cardTheme.color,
        selectedBackgroundColor: scheme.primary,
        selectedForegroundColor: scheme.onPrimary,
      ),
      segments: const [
        ButtonSegment(value: 7, label: Text('7 days')),
        ButtonSegment(value: reportDays, label: Text('$reportDays days')),
      ],
      selected: {days},
      onSelectionChanged: (s) => onChanged(s.single),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.report, required this.days, required this.onShare});

  final AdherenceReport report;
  final int days;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final c = report.total;
    final percent = c.percent!;
    final streak = report.streak;

    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Doses taken',
            style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
          Wrap(
            spacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '$percent%',
                key: const Key('report_percent'),
                style: theme.textTheme.displayMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1.5,
                ),
              ),
              Text(
                '${c.taken} of ${c.due} in $days days',
                style: theme.textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 20,
            runSpacing: 10,
            children: [
              _Stat(icon: Icons.check_circle_rounded, color: AppTheme.leaf, label: '${c.taken} taken'),
              _Stat(icon: Icons.cancel_rounded, color: AppTheme.coral, label: '${c.missed} missed'),
              _Stat(
                icon: Icons.remove_circle_rounded,
                color: scheme.outline,
                label: '${c.skipped} skipped',
              ),
              if (streak >= 2)
                _Stat(
                  icon: Icons.local_fire_department_rounded,
                  color: AppTheme.amber,
                  label: streak >= days ? 'All $days days complete' : '$streak full days in a row',
                ),
            ],
          ),
          const SizedBox(height: 18),
          FilledButton.tonalIcon(
            key: const Key('report_share'),
            onPressed: onShare,
            icon: const Icon(Icons.share_rounded),
            label: const Text('Share with doctor'),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.icon, required this.color, required this.label});

  final IconData icon;
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 22, color: color),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

class _DailyCard extends StatelessWidget {
  const _DailyCard({required this.report, required this.selectedBack, required this.onSelect});

  final AdherenceReport report;
  final int selectedBack;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final last = report.days.length - 1;
    final index = (last - selectedBack).clamp(0, last);
    final day = report.days[index];
    final c = day.count;

    final detail = c.due == 0
        ? (c.pending > 0 ? 'Nothing due so far' : 'No doses planned')
        : [
            '${c.taken} of ${c.due} taken',
            if (c.missed > 0) '${c.missed} missed',
            if (c.skipped > 0) '${c.skipped} skipped',
            if (c.pending > 0) '${c.pending} still to come',
          ].join(', ');

    return SectionCard(
      title: 'Day by day',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Solid is taken, pale is planned. Tap or slide to see a day.',
            style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          DayBars(days: report.days, selected: index, onSelect: (i) => onSelect(last - i)),
          const SizedBox(height: 14),
          Semantics(
            liveRegion: true,
            child: Container(
              key: const Key('report_day_detail'),
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 10),
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  IconButton(
                    key: const Key('report_day_before'),
                    tooltip: 'Day before',
                    onPressed: index == 0 ? null : () => onSelect(last - index + 1),
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          index == last ? 'Today' : DateFormat('EEEE, d MMMM').format(day.date),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        Text(detail, textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
                      ],
                    ),
                  ),
                  IconButton(
                    key: const Key('report_day_after'),
                    tooltip: 'Day after',
                    onPressed: index == last ? null : () => onSelect(last - index - 1),
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MedicinesCard extends StatelessWidget {
  const _MedicinesCard({required this.report});
  final AdherenceReport report;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SectionCard(
      title: 'By medicine',
      child: Column(
        children: [
          for (final (i, m) in report.medicines.indexed) ...[
            if (i > 0) const SizedBox(height: 18),
            MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Expanded(
                        child: Text(
                          [
                            m.medication.name,
                            if (m.medication.strength.trim().isNotEmpty) m.medication.strength.trim(),
                          ].join(' '),
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        '${m.count.taken} of ${m.count.due}',
                        style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ExcludeSemantics(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: m.count.taken / m.count.due,
                        minHeight: 8,
                        color: scheme.primary,
                        backgroundColor: scheme.primary.withValues(alpha: 0.16),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MissedCard extends StatefulWidget {
  const _MissedCard({required this.report});
  final AdherenceReport report;

  @override
  State<_MissedCard> createState() => _MissedCardState();
}

class _MissedCardState extends State<_MissedCard> {
  static const _few = 5;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final missed = widget.report.missed;
    final shown = _all ? missed : missed.take(_few).toList();

    return SectionCard(
      title: 'Missed doses',
      child: missed.isEmpty
          ? const _Stat(
              icon: Icons.check_circle_rounded,
              color: AppTheme.leaf,
              label: 'None. Well done!',
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final m in shown)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: MergeSemantics(
                      child: Row(
                        children: [
                          const Icon(Icons.cancel_rounded, size: 22, color: AppTheme.coral),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(m.medication.name, style: theme.textTheme.titleMedium),
                                Text(
                                  '${DateFormat('EEEE d MMM').format(m.scheduledAt)}, '
                                  '${DateFormat.jm().format(m.scheduledAt)}',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (missed.length > _few)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      key: const Key('report_show_all'),
                      onPressed: () => setState(() => _all = !_all),
                      child: Text(_all ? 'Show fewer' : 'Show all ${missed.length}'),
                    ),
                  ),
              ],
            ),
    );
  }
}
