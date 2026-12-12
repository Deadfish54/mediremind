import 'dart:convert';

/// What a dose notification carries, so "Remind me in 10 min" can show it
/// again later, even from the background without the app's data.
class ReminderPayload {
  const ReminderPayload({
    required this.title,
    required this.lines,
    required this.doseIds,
    required this.medIds,
    this.snoozedUntil,
  });

  final String title;

  /// The notification body, one line per medicine.
  final List<String> lines;

  /// Dose log ids, so a snooze is dropped once those doses are handled.
  final List<String> doseIds;
  final List<String> medIds;

  /// Set on a snoozed reminder: when it will show again.
  final DateTime? snoozedUntil;

  ReminderPayload snoozed(DateTime until) => ReminderPayload(
        title: title,
        lines: lines,
        doseIds: doseIds,
        medIds: medIds,
        snoozedUntil: until,
      );

  /// A snoozed reminder is kept when the plan is rebuilt only while it can
  /// still matter: in the future, for a medicine still taken, with a dose
  /// not yet taken or skipped.
  bool keepAfterReplan({
    required Set<String> activeMedIds,
    required Set<String> handled,
    required DateTime now,
  }) {
    final until = snoozedUntil;
    return until != null &&
        until.isAfter(now) &&
        medIds.any(activeMedIds.contains) &&
        !doseIds.every(handled.contains);
  }

  String encode() => jsonEncode({
        'title': title,
        'lines': lines,
        'doses': doseIds,
        'meds': medIds,
        if (snoozedUntil != null) 'until': snoozedUntil!.millisecondsSinceEpoch,
      });

  /// Null for anything that is not a dose reminder.
  static ReminderPayload? tryParse(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final until = json['until'] as int?;
      return ReminderPayload(
        title: json['title'] as String,
        lines: List<String>.from(json['lines'] as List),
        doseIds: List<String>.from(json['doses'] as List),
        medIds: List<String>.from(json['meds'] as List),
        snoozedUntil: until == null ? null : DateTime.fromMillisecondsSinceEpoch(until),
      );
    } on Object {
      return null;
    }
  }
}
