import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/voice_reminder_scheduler.dart';
import '../domain/reminder_planner.dart';
import '../domain/voice_message.dart';
import '../reminder_providers.dart';

/// On/off switch, language choice and a sample for voice reminders.
/// Hidden where they are not supported.
class VoiceReminderSettings extends ConsumerStatefulWidget {
  const VoiceReminderSettings({super.key});

  @override
  ConsumerState<VoiceReminderSettings> createState() => _VoiceReminderSettingsState();
}

class _VoiceReminderSettingsState extends ConsumerState<VoiceReminderSettings> {
  bool _playing = false;

  /// Shown under the buttons: this lives in a bottom sheet, which would hide a snack bar.
  VoiceOutcome? _problem;

  Future<void> _listen(VoiceLanguage language) async {
    setState(() {
      _playing = true;
      _problem = null;
    });
    var outcome = VoiceOutcome.failed;
    try {
      outcome = await ref.read(voiceReminderSchedulerProvider).playSample(language);
    } catch (e, st) {
      debugPrint('Reminders: could not play the sample: $e\n$st');
    }
    if (!mounted) return;
    setState(() {
      _playing = false;
      _problem = switch (outcome) {
        VoiceOutcome.languageMissing || VoiceOutcome.failed => outcome,
        VoiceOutcome.spoken || VoiceOutcome.interrupted => null,
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheduler = ref.watch(voiceReminderSchedulerProvider);
    if (!scheduler.isSupported) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final settings = ref.watch(voiceSettingsProvider).valueOrNull;
    final notifier = ref.read(voiceSettingsProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SwitchListTile(
          key: const Key('voice_reminders_switch'),
          contentPadding: EdgeInsets.zero,
          secondary: Icon(Icons.record_voice_over_rounded, color: scheme.onSurfaceVariant),
          title: const Text('Voice reminders'),
          subtitle: Text('Medi speaks ${ReminderPlanner.voiceLead.inMinutes} minutes before each medicine'),
          value: settings?.enabled ?? false,
          onChanged: settings == null ? null : notifier.setEnabled, // null while loading
        ),
        if (settings != null && settings.enabled)
          Padding(
            // Lines up with the text of the tiles above and below.
            padding: const EdgeInsets.only(left: 40, bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final language in VoiceLanguage.values)
                      ChoiceChip(
                        key: Key('voice_language_${language.code}'),
                        label: Text(language.label),
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                        showCheckmark: false,
                        selectedColor: scheme.primary,
                        labelStyle: theme.chipTheme.labelStyle?.copyWith(
                          color: settings.language == language ? scheme.onPrimary : scheme.onSurface,
                        ),
                        selected: settings.language == language,
                        onSelected: (_) {
                          setState(() => _problem = null);
                          notifier.setLanguage(language);
                        },
                      ),
                  ],
                ),
                TextButton.icon(
                  key: const Key('voice_listen'),
                  style: TextButton.styleFrom(padding: const EdgeInsets.only(right: 12)),
                  onPressed: _playing ? null : () => _listen(settings.language),
                  icon: Icon(_playing ? Icons.graphic_eq_rounded : Icons.volume_up_rounded),
                  label: Text(_playing ? 'Speaking…' : 'Listen'),
                ),
                if (_problem != null)
                  _ProblemNote(
                    problem: _problem!,
                    onInstall: scheduler.installVoices,
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ProblemNote extends StatelessWidget {
  const _ProblemNote({required this.problem, required this.onInstall});

  final VoiceOutcome problem;
  final VoidCallback onInstall;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            problem == VoiceOutcome.languageMissing
                ? 'This phone has no Bangla voice yet, so Medi will speak English. '
                    'You can add Bangla for free.'
                : 'This phone could not speak. Please check its text-to-speech settings.',
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error),
          ),
          TextButton(
            key: const Key('voice_install'),
            style: TextButton.styleFrom(padding: const EdgeInsets.only(right: 12)),
            onPressed: onInstall,
            child: Text(problem == VoiceOutcome.languageMissing ? 'Add Bangla voice' : 'Open settings'),
          ),
        ],
      ),
    );
  }
}
