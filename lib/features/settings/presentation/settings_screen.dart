import 'package:firebase_auth/firebase_auth.dart' show User;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/day_part.dart';
import '../../../core/widgets/brand_page.dart';
import '../../../core/widgets/medi_buddy.dart';
import '../../auth/auth_providers.dart';
import '../../medications/medication_providers.dart';
import '../../reminders/presentation/voice_reminder_settings.dart';
import '../../reminders/reminder_providers.dart';

/// Account, reminders, voice and app information.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final part = DayPart.of(ref.watch(nowProvider));
    final user = ref.watch(authStateProvider).valueOrNull;

    return BrandPage(
      part: part,
      header: (side) => BrandTitle(
        part: part,
        side: side,
        title: 'Settings',
        subtitle: 'Account, reminders and voice',
      ),
      slivers: (side) => [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(side, 20, side, 32),
          sliver: SliverList.list(
            children: [
              _ProfileCard(user: user),
              const SizedBox(height: 16),
              const _RemindersCard(),
              const SizedBox(height: 16),
              const SectionCard(
                title: 'Voice',
                padding: EdgeInsets.fromLTRB(20, 20, 20, 8),
                child: VoiceReminderSettings(),
              ),
              const SizedBox(height: 16),
              const _AboutCard(),
              const SizedBox(height: 16),
              _SignOutButton(user: user),
              const SizedBox(height: 24),
              Text(
                'MediRemind helps you remember your medicines. It does not replace '
                'advice from your doctor or pharmacist.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

String _initials(String? name, String? email) {
  final words = (name ?? '').trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isNotEmpty) {
    return words.take(2).map((w) => w.characters.first.toUpperCase()).join();
  }
  final e = (email ?? '').trim();
  return e.isEmpty ? '?' : e.characters.first.toUpperCase();
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.user});
  final User? user;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final name = (user?.displayName ?? '').trim();
    final email = user?.email ?? '';
    return SectionCard(
      child: Row(
        children: [
          CircleAvatar(
            radius: 30,
            backgroundColor: scheme.primaryContainer,
            foregroundColor: scheme.onPrimaryContainer,
            child: Text(
              _initials(name, email),
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.isEmpty ? 'Your account' : name,
                  style: theme.textTheme.titleLarge,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (email.isNotEmpty)
                  Text(
                    email,
                    style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Whether reminders can work, with a button to fix what is off.
class _RemindersCard extends ConsumerWidget {
  const _RemindersCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(remindersEnabledProvider).valueOrNull;
    final onTime = ref.watch(remindersOnTimeProvider).valueOrNull;
    final service = ref.read(reminderServiceProvider);

    Future<void> turnOn() async {
      final messenger = ScaffoldMessenger.of(context);
      final granted = await service.requestPermission();
      ref
        ..invalidate(remindersEnabledProvider)
        ..invalidate(reminderSyncProvider);
      if (!granted) {
        messenger.showSnackBar(const SnackBar(
          content: Text("Please allow notifications for MediRemind in your phone's Settings."),
        ));
      }
    }

    return SectionCard(
      title: 'Reminders',
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      child: Column(
        children: [
          _StatusRow(
            key: const Key('settings_notifications'),
            icon: Icons.notifications_rounded,
            title: 'Notifications',
            ok: enabled,
            okText: 'On',
            offText: 'Off, so Medi cannot remind you',
            action: 'Turn on',
            onFix: turnOn,
          ),
          _StatusRow(
            key: const Key('settings_on_time'),
            icon: Icons.alarm_rounded,
            title: 'On-time alarms',
            ok: onTime,
            okText: 'Allowed',
            offText: 'Not allowed, so reminders may be late and Medi cannot speak',
            action: 'Allow',
            // Opens system settings; re-checked when the app comes back.
            onFix: service.requestOnTime,
          ),
        ],
      ),
    );
  }
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({
    super.key,
    required this.icon,
    required this.title,
    required this.ok,
    required this.okText,
    required this.offText,
    required this.action,
    required this.onFix,
  });

  final IconData icon;
  final String title;

  /// Null while it is being checked.
  final bool? ok;
  final String okText;
  final String offText;
  final String action;
  final VoidCallback onFix;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: scheme.onSurfaceVariant),
      title: Text(title),
      subtitle: Text(switch (ok) { null => 'Checking…', true => okText, false => offText }),
      trailing: switch (ok) {
        null => null,
        true => const Icon(Icons.check_circle_rounded, color: AppTheme.leaf),
        false => FilledButton.tonal(
            style: FilledButton.styleFrom(minimumSize: const Size(88, 48)),
            onPressed: onFix,
            child: Text(action),
          ),
      },
    );
  }
}

class _AboutCard extends ConsumerWidget {
  const _AboutCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    return SectionCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      child: Column(
        children: [
          const _ChangePasswordTile(),
          const Divider(height: 1),
          ListTile(
            key: const Key('settings_about'),
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.info_outline_rounded, color: scheme.onSurfaceVariant),
            title: const Text('About MediRemind'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => showAboutDialog(
              context: context,
              applicationName: 'MediRemind',
              applicationIcon: const MediBuddy(size: 56),
              applicationLegalese: 'Medicine reminders for elderly patients and '
                  'their families.\nCSE 464, East Delta University.',
            ),
          ),
        ],
      ),
    );
  }
}

/// Emails a link, the same way as "Forgot password?" on the login screen.
class _ChangePasswordTile extends ConsumerWidget {
  const _ChangePasswordTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final email = ref.watch(authStateProvider).valueOrNull?.email ?? '';

    Future<void> change() async {
      final messenger = ScaffoldMessenger.of(context);
      final repo = ref.read(authRepositoryProvider);
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          icon: Icon(Icons.lock_reset_rounded, color: scheme.primary),
          title: const Text('Change password?'),
          content: Text('We will email a link to $email where you can choose a new password.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Send link'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
      String message;
      try {
        await repo.sendPasswordReset(email);
        message = 'Link sent. Please check your email.';
      } catch (e) {
        debugPrint('Settings: password link failed: $e');
        message = '$e';
      }
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }

    return ListTile(
      key: const Key('settings_password'),
      contentPadding: EdgeInsets.zero,
      enabled: email.isNotEmpty,
      leading: Icon(Icons.lock_outline_rounded, color: scheme.onSurfaceVariant),
      title: const Text('Change password'),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: change,
    );
  }
}

class _SignOutButton extends ConsumerWidget {
  const _SignOutButton({required this.user});
  final User? user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    return OutlinedButton.icon(
      key: const Key('sign_out'),
      style: OutlinedButton.styleFrom(
        foregroundColor: scheme.error,
        backgroundColor: Theme.of(context).cardTheme.color,
      ),
      onPressed: () async {
        final repo = ref.read(authRepositoryProvider);
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            icon: Icon(Icons.logout_rounded, color: scheme.error),
            title: const Text('Sign out?'),
            content: const Text(
              'You will need your email and password to sign back in. '
              'Reminders stop until then.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                style: TextButton.styleFrom(foregroundColor: scheme.error),
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Sign out'),
              ),
            ],
          ),
        );
        if (confirmed == true) await repo.signOut();
      },
      icon: const Icon(Icons.logout_rounded),
      label: const Text('Sign out'),
    );
  }
}
