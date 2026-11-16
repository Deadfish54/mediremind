import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/medi_buddy.dart';
import '../../../core/widgets/state_views.dart';
import '../../auth/auth_providers.dart';
import '../domain/dose_log.dart';
import '../domain/schedule_logic.dart';
import '../medication_providers.dart';
import 'widgets/dose_card.dart';

class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dosesAsync = ref.watch(todayDosesProvider);
    final user = ref.watch(authStateProvider).valueOrNull;
    final uid = user?.uid;
    final firstName = (user?.displayName ?? '').trim().split(' ').first;

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(AppRoutes.addMedicine),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add medicine'),
      ),
      body: dosesAsync.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(
          message: 'Could not load your medicines.\n$e',
          onRetry: () => ref.invalidate(medicationsProvider),
        ),
        data: (doses) {
          final now = DateTime.now();
          final repo = ref.read(medicationRepositoryProvider);

          Future<void> markTaken(TodayDose d) async {
            if (uid == null) return;
            HapticFeedback.mediumImpact();
            final messenger = ScaffoldMessenger.of(context);
            try {
              await repo.markTaken(uid, d.log, d.medication);
              messenger.showSnackBar(SnackBar(
                content: Text('${d.medication.name} marked as taken'),
              ));
            } catch (_) {
              messenger.showSnackBar(const SnackBar(
                content: Text('Could not save. Check your internet and try again.'),
              ));
            }
          }

          final groups = _groupByPartOfDay(doses);

          return LayoutBuilder(
            builder: (context, constraints) {
              // Centre the content at 720dp on tablets / landscape.
              final side = math.max(16.0, (constraints.maxWidth - 720) / 2);
              return CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: _TodayHeader(
                      firstName: firstName,
                      doses: doses,
                      now: now,
                      horizontalPadding: side,
                      onSignOut: () => ref.read(authRepositoryProvider).signOut(),
                    ),
                  ),
                  if (doses.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: EmptyView(
                        icon: Icons.medication_outlined,
                        title: 'No medicines yet',
                        subtitle: 'Add your first medicine and we will remind you on time.',
                        illustration: const MediBuddy(size: 150),
                        action: FilledButton.icon(
                          style: FilledButton.styleFrom(minimumSize: const Size(240, 56)),
                          onPressed: () => context.push(AppRoutes.addMedicine),
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('Add a medicine'),
                        ),
                      ),
                    )
                  else
                    for (final group in groups) ...[
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(side, 24, side, 12),
                        sliver: SliverToBoxAdapter(child: _SectionHeader(group: group)),
                      ),
                      SliverPadding(
                        padding: EdgeInsets.symmetric(horizontal: side),
                        sliver: SliverList.separated(
                          itemCount: group.doses.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 12),
                          itemBuilder: (context, i) {
                            final d = group.doses[i];
                            return DoseCard(
                              medication: d.medication,
                              log: d.log,
                              isMissed: ScheduleLogic.isMissed(d.log, now),
                              onTaken: uid == null ? null : () => markTaken(d),
                              onSkip: uid == null ? null : () => repo.markSkipped(uid, d.log),
                            );
                          },
                        ),
                      ),
                    ],
                  const SliverToBoxAdapter(child: SizedBox(height: 110)),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Header: greeting + daily progress ring + next dose.
// ---------------------------------------------------------------------------

class _TodayHeader extends StatelessWidget {
  const _TodayHeader({
    required this.firstName,
    required this.doses,
    required this.now,
    required this.horizontalPadding,
    required this.onSignOut,
  });

  final String firstName;
  final List<TodayDose> doses;
  final DateTime now;
  final double horizontalPadding;
  final VoidCallback onSignOut;

  String get _greeting {
    final h = now.hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final total = doses.length;
    final taken = doses.where((d) => d.log.status == DoseStatus.taken).length;
    final progress = total == 0 ? 0.0 : taken / total;

    TodayDose? next;
    var missedCount = 0;
    for (final d in doses) {
      if (d.log.status != DoseStatus.pending) continue;
      if (ScheduleLogic.isMissed(d.log, now)) {
        missedCount++;
      } else {
        next ??= d;
      }
    }

    // Medi's mood follows the day.
    final BuddyMood mood;
    if (total > 0 && taken == total) {
      mood = (now.hour >= 22 || now.hour < 5) ? BuddyMood.sleepy : BuddyMood.happy;
    } else if (missedCount > 0) {
      mood = BuddyMood.worried;
    } else {
      mood = BuddyMood.waving;
    }

    final String headline;
    final String detail;
    if (total == 0) {
      headline = 'Nothing scheduled';
      detail = 'Add a medicine to get started.';
    } else if (taken == total) {
      headline = 'All done for today';
      detail = 'Great job taking every dose.';
    } else {
      headline = '$taken of $total doses taken';
      detail = next != null
          ? 'Next: ${next.medication.name} at ${DateFormat.jm().format(next.log.scheduledAt)}'
          : '$missedCount missed — take them if your doctor allows.';
    }

    return Container(
      decoration: BoxDecoration(
        gradient: brandGradient(scheme),
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(horizontalPadding + 4, 12, horizontalPadding, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          DateFormat('EEEE, d MMMM').format(now),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: Colors.white.withValues(alpha: 0.8),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          firstName.isEmpty ? _greeting : '$_greeting, $firstName',
                          style: theme.textTheme.headlineSmall?.copyWith(color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Sign out',
                    onPressed: onSignOut,
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha: 0.15),
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.logout_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                ),
                child: Row(
                  children: [
                    _ProgressRing(progress: progress, taken: taken, total: total),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            headline,
                            style: theme.textTheme.titleLarge?.copyWith(color: Colors.white),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            detail,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: Colors.white.withValues(alpha: 0.9),
                            ),
                          ),
                        ],
                      ),
                    ),
                    // The empty state shows a big Medi, so skip the small one.
                    if (total > 0) MediBuddy(mood: mood, size: 68),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProgressRing extends StatelessWidget {
  const _ProgressRing({required this.progress, required this.taken, required this.total});

  final double progress;
  final int taken;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$taken of $total doses taken today',
      child: SizedBox.square(
        dimension: 76,
        child: Stack(
          fit: StackFit.expand,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: progress),
              duration: const Duration(milliseconds: 700),
              curve: Curves.easeOutCubic,
              builder: (_, value, __) => CircularProgressIndicator(
                value: value,
                strokeWidth: 8,
                strokeCap: StrokeCap.round,
                color: Colors.white,
                backgroundColor: Colors.white.withValues(alpha: 0.25),
              ),
            ),
            Center(
              child: Text(
                total == 0 ? '–' : '$taken/$total',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Time-of-day sections.
// ---------------------------------------------------------------------------

class _DoseGroup {
  _DoseGroup(this.title, this.icon, this.color);
  final String title;
  final IconData icon;
  final Color color;
  final List<TodayDose> doses = [];
}

List<_DoseGroup> _groupByPartOfDay(List<TodayDose> doses) {
  final morning = _DoseGroup('Morning', Icons.wb_sunny_rounded, AppTheme.amber);
  final afternoon = _DoseGroup('Afternoon', Icons.light_mode_rounded, const Color(0xFFEA580C));
  final evening = _DoseGroup('Evening', Icons.wb_twilight_rounded, const Color(0xFFDB2777));
  final night = _DoseGroup('Night', Icons.nightlight_round, const Color(0xFF6366F1));

  for (final d in doses) {
    final h = d.log.scheduledAt.hour;
    if (h < 12) {
      morning.doses.add(d);
    } else if (h < 17) {
      afternoon.doses.add(d);
    } else if (h < 21) {
      evening.doses.add(d);
    } else {
      night.doses.add(d);
    }
  }
  return [morning, afternoon, evening, night].where((g) => g.doses.isNotEmpty).toList();
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.group});
  final _DoseGroup group;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final done = group.doses.where((d) => d.log.status == DoseStatus.taken).length;
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: group.color.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(group.icon, color: group.color, size: 22),
        ),
        const SizedBox(width: 12),
        Text(group.title, style: theme.textTheme.titleLarge),
        const Spacer(),
        Text(
          '$done/${group.doses.length}',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
