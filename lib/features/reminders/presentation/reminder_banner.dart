import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../reminder_providers.dart';

/// Shown on Today only when reminders cannot work properly:
/// notifications are off, or Android will not let them ring on time.
/// Hidden otherwise, so it never nags once everything is set up.
class ReminderBanner extends ConsumerWidget {
  const ReminderBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(remindersEnabledProvider).valueOrNull;
    final onTime = ref.watch(remindersOnTimeProvider).valueOrNull;
    final service = ref.read(reminderServiceProvider);

    void recheck() {
      ref
        ..invalidate(remindersEnabledProvider)
        ..invalidate(remindersOnTimeProvider)
        ..invalidate(reminderSyncProvider); // re-plan with the new permissions
    }

    if (enabled == false) {
      return _Banner(
        key: const Key('reminders_off_banner'),
        icon: Icons.notifications_off_rounded,
        color: AppTheme.coral,
        title: 'Turn on reminders',
        message: 'Medi can only remind you when notifications are on.',
        action: 'Turn on',
        onPressed: () async {
          final granted = await service.requestPermission();
          recheck();
          if (!granted && context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text("Please allow notifications for MediRemind in your phone's Settings."),
            ));
          }
        },
      );
    }
    if (enabled == true && onTime == false) {
      return _Banner(
        key: const Key('reminders_on_time_banner'),
        icon: Icons.alarm_rounded,
        color: AppTheme.amber,
        title: 'Get reminders on time',
        message: 'Allow "Alarms & reminders" so Medi rings on time and can speak to you.',
        action: 'Allow',
        // Opens system settings; Today re-checks when the app comes back.
        onPressed: service.requestOnTime,
      );
    }
    return const SizedBox.shrink();
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.message,
    required this.action,
    required this.onPressed,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String message;
  final String action;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      margin: const EdgeInsets.only(top: 20), // only takes space when shown
      padding: const EdgeInsets.fromLTRB(16, 16, 12, 12),
      decoration: BoxDecoration(
        color: theme.cardTheme.color,
        borderRadius: BorderRadius.circular(AppTheme.radius),
        border: Border.all(color: color.withValues(alpha: 0.45), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(
                      message,
                      style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.tonal(
              style: FilledButton.styleFrom(minimumSize: const Size(120, 48)),
              onPressed: onPressed,
              child: Text(action),
            ),
          ),
        ],
      ),
    );
  }
}
