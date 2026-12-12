import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../domain/reminder_payload.dart';

/// How MediRemind's notifications look, shared by the app and by the
/// background handler that runs when "Remind me in 10 min" is tapped.
class ReminderNotifications {
  ReminderNotifications._();

  static const icon = 'ic_stat_medi';
  static const _color = Color(0xFF0F766E);

  static const snoozeAction = 'snooze';
  static const snoozeFor = Duration(minutes: 10);

  // Notification ids: dose reminders use 1..400 (ReminderPlanner), refill
  // reminders 1000+ and snoozed reminders 2000+; the voice heads-up is 900001.
  static const refillIdBase = 1000;
  static const snoozeIdBase = 2000;

  static int snoozeId(int fromId) => snoozeIdBase + fromId % 1000;
  static bool isSnooze(int id) => id >= snoozeIdBase && id < snoozeIdBase + 1000;

  static NotificationDetails dose(String title, List<String> lines) => NotificationDetails(
        android: AndroidNotificationDetails(
          'dose_reminders',
          'Dose reminders',
          channelDescription: 'Tells you when it is time to take a medicine',
          icon: icon,
          importance: Importance.max,
          priority: Priority.high,
          category: AndroidNotificationCategory.reminder,
          color: _color,
          styleInformation: BigTextStyleInformation(lines.join('\n')),
          ticker: title,
          actions: [
            AndroidNotificationAction(
              snoozeAction,
              'Remind me in ${snoozeFor.inMinutes} min',
              // Handled in the background; the app does not open.
              showsUserInterface: false,
              cancelNotification: true,
            ),
          ],
        ),
        iOS: const DarwinNotificationDetails(interruptionLevel: InterruptionLevel.timeSensitive),
      );

  static NotificationDetails refill(String body) => NotificationDetails(
        android: AndroidNotificationDetails(
          'refill_reminders',
          'Refill reminders',
          channelDescription: 'Tells you when a medicine is running low',
          icon: icon,
          importance: Importance.high,
          priority: Priority.high,
          category: AndroidNotificationCategory.reminder,
          color: _color,
          styleInformation: BigTextStyleInformation(body),
        ),
        iOS: const DarwinNotificationDetails(),
      );
}

/// Runs in a background isolate when "Remind me in 10 min" is tapped, even
/// while the app is closed: shows the same reminder again later. It must not
/// call initialize(), which would replace the app's own registration.
@pragma('vm:entry-point')
Future<void> onReminderAction(NotificationResponse response) async {
  if (response.actionId != ReminderNotifications.snoozeAction) return;
  final payload = ReminderPayload.tryParse(response.payload);
  if (payload == null) return;
  try {
    await snoozeReminder(FlutterLocalNotificationsPlugin(), response.id ?? 0, payload, DateTime.now());
  } catch (e, st) {
    debugPrint('Reminders: snooze failed: $e\n$st');
  }
}

/// Shows [payload] again [ReminderNotifications.snoozeFor] after [now], under
/// one id per original reminder, so snoozing twice moves it rather than doubling it.
Future<void> snoozeReminder(
  FlutterLocalNotificationsPlugin plugin,
  int fromId,
  ReminderPayload payload,
  DateTime now,
) async {
  tzdata.initializeTimeZones(); // UTC needs no time zone lookup
  final snoozed = payload.snoozed(now.add(ReminderNotifications.snoozeFor));
  await scheduleReminder(plugin, ReminderNotifications.snoozeId(fromId), snoozed);
}

/// Schedules a dose reminder at its snooze time.
Future<void> scheduleReminder(FlutterLocalNotificationsPlugin plugin, int id, ReminderPayload payload) async {
  final android = plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
  final exact = await android?.canScheduleExactNotifications() ?? true;
  await plugin.zonedSchedule(
    id: id,
    scheduledDate: tz.TZDateTime.from(payload.snoozedUntil!, tz.UTC),
    title: payload.title,
    body: payload.lines.join('\n'),
    notificationDetails: ReminderNotifications.dose(payload.title, payload.lines),
    androidScheduleMode:
        exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
    payload: payload.encode(),
  );
}
