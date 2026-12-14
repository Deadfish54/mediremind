import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/day_part.dart';
import '../../../core/widgets/brand_backdrop.dart';
import '../../../core/widgets/brand_page.dart';
import '../../../core/widgets/medi_buddy.dart';
import '../../../core/widgets/state_views.dart';
import '../../auth/auth_providers.dart';
import '../../reminders/presentation/reminder_banner.dart';
import '../domain/dose_log.dart';
import '../domain/schedule_logic.dart';
import '../medication_providers.dart';
import 'widgets/dose_card.dart';
import 'widgets/medicine_sheet.dart';

class TodayScreen extends ConsumerStatefulWidget {
  const TodayScreen({super.key});

  @override
  ConsumerState<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends ConsumerState<TodayScreen> {
  /// Confirms a dose action at once, with Undo. Firestore applies writes to
  /// its local cache immediately and syncs later (offline too), so we do not
  /// wait for the server; we only speak up if the write actually fails.
  void _confirm(String message, Future<void> write, Future<void> Function() undo) {
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 6),
        persist: false, // auto-dismiss even though it has an action
        action: SnackBarAction(label: 'Undo', onPressed: () => _guard(messenger, undo())),
      ));
    _guard(messenger, write);
  }

  void _guard(ScaffoldMessengerState messenger, Future<void> write) {
    write.catchError((Object e, StackTrace st) {
      debugPrint('Today: saving a dose failed: $e\n$st');
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Could not save that. Please try again.')));
    });
  }

  @override
  Widget build(BuildContext context) {
    final dosesAsync = ref.watch(todayDosesProvider);
    final now = ref.watch(nowProvider); // ticks, so "missed" and "next" stay current
    final part = DayPart.of(now);
    final user = ref.watch(authStateProvider).valueOrNull;
    final uid = user?.uid;
    final firstName = (user?.displayName ?? '').trim().split(' ').first;

    Widget plain(Widget child, SystemUiOverlayStyle overlay) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: overlay,
          child: AppBackdrop(
            part: part,
            child: Material(
              type: MaterialType.transparency,
              child: SizedBox.expand(child: child),
            ),
          ),
        );

    return dosesAsync.when(
      loading: () => plain(const _TodaySkeleton(), AppTheme.onBrandOverlay),
      error: (e, st) {
        debugPrint('Today: failed to load medicines: $e\n$st');
        return plain(
          ErrorView(
            message: 'We could not load your medicines. '
                'Check your internet connection and try again.',
            onRetry: () => ref.invalidate(medicationsProvider),
          ),
          Theme.of(context).appBarTheme.systemOverlayStyle!,
        );
      },
      data: (doses) {
        final repo = ref.read(medicationRepositoryProvider);

        void markTaken(String uid, TodayDose d) {
          HapticFeedback.mediumImpact();
          _confirm(
            '${d.medication.name} marked as taken',
            repo.markTaken(uid, d.log, d.medication),
            () => repo.undoDose(uid, d.log, d.medication, restoreStock: true),
          );
        }

        void markSkipped(String uid, TodayDose d) {
          HapticFeedback.selectionClick();
          _confirm(
            '${d.medication.name} skipped',
            repo.markSkipped(uid, d.log),
            () => repo.undoDose(uid, d.log, d.medication, restoreStock: false),
          );
        }

        final hasMedicines = ref.watch(medicationsProvider).valueOrNull?.isNotEmpty ?? false;

        return BrandPage(
          part: part,
          header: (side) => _TodayHeader(
            firstName: firstName,
            doses: doses,
            hasMedicines: hasMedicines,
            now: now,
            horizontalPadding: side,
            onAccount: () => context.go(AppRoutes.settings),
          ),
          slivers: (side) => [
            if (hasMedicines)
              SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: side),
                sliver: const SliverToBoxAdapter(child: ReminderBanner()),
              ),
            if (doses.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: hasMedicines
                    ? const EmptyView(
                        icon: Icons.event_available_rounded,
                        title: 'Nothing to take today',
                        subtitle: 'Enjoy your day. Your next doses will show here.',
                        illustration: MediBuddy(size: 130),
                      )
                    : EmptyView(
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
            else
              for (final group in _groupByPartOfDay(doses)) ...[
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
                        onTaken: uid == null ? null : () => markTaken(uid, d),
                        onSkip: uid == null ? null : () => markSkipped(uid, d),
                        onOpen: () => showMedicineSheet(context, ref, uid, d.medication),
                      );
                    },
                  ),
                ),
              ],
            const SliverToBoxAdapter(child: SizedBox(height: 110)), // clear of the Add button
          ],
        );
      },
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
    required this.hasMedicines,
    required this.now,
    required this.horizontalPadding,
    required this.onAccount,
  });

  final String firstName;
  final List<TodayDose> doses;
  final bool hasMedicines;
  final DateTime now;
  final double horizontalPadding;
  final VoidCallback onAccount;

  String get _greeting {
    final h = now.hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
      detail = hasMedicines ? 'No doses are due today.' : 'Add a medicine to get started.';
    } else if (taken == total) {
      headline = 'All done for today';
      detail = 'Great job taking every dose.';
    } else {
      headline = '$taken of $total ${total == 1 ? 'dose' : 'doses'} taken';
      detail = next != null
          ? 'Next: ${next.medication.name} at ${DateFormat.jm().format(next.log.scheduledAt)}'
          : '$missedCount missed. Ask your doctor before taking a late dose.';
    }

    return BrandHeaderBackground(
      part: DayPart.of(now),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(horizontalPadding + 4, 12, horizontalPadding, 8),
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
                            color: Colors.white.withValues(alpha: 0.9),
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
                  Semantics(
                    button: true,
                    label: 'Account',
                    excludeSemantics: true,
                    child: Tooltip(
                      message: 'Account',
                      child: InkWell(
                        key: const Key('account_button'),
                        onTap: onAccount,
                        customBorder: const CircleBorder(),
                        child: Container(
                          width: 48,
                          height: 48,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white.withValues(alpha: 0.18),
                            border: Border.all(color: Colors.white.withValues(alpha: 0.45), width: 1.5),
                          ),
                          child: firstName.isEmpty
                              ? const Icon(Icons.person_rounded, color: Colors.white)
                              : Text(
                                  firstName.characters.first.toUpperCase(),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 19,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AppTheme.onBrandGlass,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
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

// ---------------------------------------------------------------------------
// Loading skeleton: the shape of the screen, gently pulsing, instead of a
// bare spinner. Holds still when the system asks to reduce motion.
// ---------------------------------------------------------------------------

class _TodaySkeleton extends StatefulWidget {
  const _TodaySkeleton();

  @override
  State<_TodaySkeleton> createState() => _TodaySkeletonState();
}

class _TodaySkeletonState extends State<_TodaySkeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
    lowerBound: 0.45,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduceMotion) {
      _pulse.stop();
      _pulse.value = 0.8;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final block = scheme.onSurface.withValues(alpha: 0.08);
    final onBrand = Colors.white.withValues(alpha: 0.22);

    Widget bar(double width, double height, Color color) => Container(
          width: width,
          height: height,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(height / 2)),
        );

    Widget card() => Container(
          height: 104,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Theme.of(context).cardTheme.color,
            borderRadius: BorderRadius.circular(AppTheme.radius),
            border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
          ),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(color: block, borderRadius: BorderRadius.circular(16)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [bar(140, 16, block), const SizedBox(height: 10), bar(90, 12, block)],
                ),
              ),
              bar(96, 44, block),
            ],
          ),
        );

    return Semantics(
      label: 'Loading your medicines',
      child: FadeTransition(
        opacity: _pulse,
        child: ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          children: [
            BrandHeaderBackground(
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      bar(150, 14, onBrand),
                      const SizedBox(height: 12),
                      bar(230, 24, onBrand),
                      const SizedBox(height: 24),
                      Container(
                        height: 112,
                        decoration: BoxDecoration(
                          color: AppTheme.onBrandGlass,
                          borderRadius: BorderRadius.circular(24),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 28, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  bar(120, 20, block),
                  const SizedBox(height: 14),
                  card(),
                  const SizedBox(height: 12),
                  card(),
                  const SizedBox(height: 12),
                  card(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
