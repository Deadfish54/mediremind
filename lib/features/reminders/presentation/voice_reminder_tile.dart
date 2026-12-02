import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/reminder_planner.dart';
import '../reminder_providers.dart';

/// On/off switch for voice reminders (hidden where they are not supported).
class VoiceReminderTile extends ConsumerWidget {
  const VoiceReminderTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(voiceReminderSchedulerProvider).isSupported) return const SizedBox.shrink();
    final enabled = ref.watch(voiceRemindersEnabledProvider).valueOrNull;
    return SwitchListTile(
      key: const Key('voice_reminders_switch'),
      contentPadding: EdgeInsets.zero,
      secondary: Icon(
        Icons.record_voice_over_rounded,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
      title: const Text('Voice reminders'),
      subtitle: Text('Medi speaks ${ReminderPlanner.voiceLead.inMinutes} minutes before each medicine'),
      value: enabled ?? false,
      onChanged: enabled == null
          ? null // still loading
          : (on) => ref.read(voiceRemindersEnabledProvider.notifier).set(on),
    );
  }
}
