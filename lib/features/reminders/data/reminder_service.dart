import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:intl/intl.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../medications/domain/dose_log.dart';
import '../../medications/domain/medication.dart';
import '../../medications/presentation/medicine_labels.dart';
import '../domain/reminder_payload.dart';
import '../domain/reminder_planner.dart';
import 'reminder_notifications.dart';
import 'voice_reminder_scheduler.dart';

/// Schedules dose reminders as local notifications, so they arrive even
/// when the app is closed or the phone is offline. The plugin re-registers
/// them after a reboot (see the boot receiver in AndroidManifest.xml).
class ReminderService {
  ReminderService(this._plugin, this._voice);

  final FlutterLocalNotificationsPlugin _plugin;
  final VoiceReminderScheduler _voice;

  Future<void>? _init;

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  Future<void> _ensureInit() => _init ??= _initialize();

  Future<void> _initialize() async {
    tzdata.initializeTimeZones();
    try {
      final zone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zone.identifier));
    } catch (e) {
      // Fall back to any zone with the phone's current UTC offset, so
      // reminders still ring at the right wall-clock time.
      final offset = DateTime.now().timeZoneOffset;
      final match = tz.timeZoneDatabase.locations.values.where(
        (l) => l.currentTimeZone.offset == offset,
      );
      if (match.isNotEmpty) tz.setLocalLocation(match.first);
      debugPrint('Reminders: could not read the time zone ($e); using ${tz.local.name}');
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings(ReminderNotifications.icon),
        // Ask on iOS from the "Turn on reminders" banner, not at launch.
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestSoundPermission: false,
          requestBadgePermission: false,
        ),
      ),
      // "Remind me in 10 min", tapped while the app may be closed.
      onDidReceiveBackgroundNotificationResponse: onReminderAction,
    );
  }

  /// Whether the user allows notifications (always true before Android 13).
  Future<bool> areEnabled() async {
    await _ensureInit();
    return await _android?.areNotificationsEnabled() ?? true;
  }

  /// Shows the system permission prompt. Returns whether it was granted.
  Future<bool> requestPermission() async {
    await _ensureInit();
    final android = _android;
    if (android != null) return await android.requestNotificationsPermission() ?? false;
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    return await ios?.requestPermissions(alert: true, sound: true, badge: true) ?? false;
  }

  /// Whether reminders can ring at the exact minute (Android 12+ asks the
  /// user for "Alarms & reminders"); otherwise they may be a few minutes late.
  Future<bool> canRingOnTime() async {
    await _ensureInit();
    return await _android?.canScheduleExactNotifications() ?? true;
  }

  /// Opens the system "Alarms & reminders" setting for this app.
  Future<void> requestOnTime() async {
    await _ensureInit();
    await _android?.requestExactAlarmsPermission();
  }

  // --- Scheduling --------------------------------------------------------------

  ({List<Medication> meds, Set<String> handled})? _pending;
  bool _syncing = false;

  /// Replaces all scheduled reminders with a fresh plan for [meds].
  /// Calls that arrive while a sync is running are coalesced: only the
  /// latest state is applied, so plans never interleave.
  Future<void> sync(List<Medication> meds, {Set<String> handled = const {}}) async {
    _pending = (meds: meds, handled: handled);
    if (_syncing) return;
    _syncing = true;
    try {
      while (_pending != null) {
        final job = _pending!;
        _pending = null;
        await _apply(job.meds, job.handled);
      }
    } catch (e, st) {
      debugPrint('Reminders: sync failed: $e\n$st');
    } finally {
      _syncing = false;
    }
  }

  /// Removes every scheduled reminder (e.g. on sign-out). Goes through
  /// [sync] so a plan that is still being applied cannot come back.
  Future<void> clear() => sync(const []);

  Future<void> _apply(List<Medication> meds, Set<String> handled) async {
    await _ensureInit();
    final now = DateTime.now();
    final plans = ReminderPlanner.plan(meds, now, handled: handled);
    final refills = ReminderPlanner.planRefills(meds, now);
    try {
      await _voice.replaceAll(plans, now);
    } catch (e, st) {
      // The dose notifications below matter more; never lose them over this.
      debugPrint('Reminders: voice reminders failed: $e\n$st');
    }

    // Snoozed reminders were set from a notification, not from the plan:
    // keep those that still matter, then rebuild everything else.
    final activeMedIds = {for (final m in meds) if (m.active) m.id};
    final snoozes = [
      for (final p in await _plugin.pendingNotificationRequests())
        if (ReminderNotifications.isSnooze(p.id))
          if (ReminderPayload.tryParse(p.payload) case final payload?
              when payload.keepAfterReplan(activeMedIds: activeMedIds, handled: handled, now: now))
            (id: p.id, payload: payload),
    ];
    await _plugin.cancelAll();

    final mode = await canRingOnTime()
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;
    tz.TZDateTime local(DateTime d) => tz.TZDateTime(tz.local, d.year, d.month, d.day, d.hour, d.minute);

    for (final p in plans) {
      final (title, lines) = _texts(p);
      await _plugin.zonedSchedule(
        id: p.id,
        scheduledDate: local(p.at),
        title: title,
        body: lines.join('\n'),
        androidScheduleMode: mode,
        notificationDetails: ReminderNotifications.dose(title, lines),
        payload: ReminderPayload(
          title: title,
          lines: lines,
          doseIds: [for (final m in p.medications) DoseLog.idFor(m.id, p.at)],
          medIds: [for (final m in p.medications) m.id],
        ).encode(),
      );
    }
    for (final (i, r) in refills.indexed) {
      await _plugin.zonedSchedule(
        id: ReminderNotifications.refillIdBase + i,
        scheduledDate: local(r.at),
        title: r.title,
        body: r.body,
        androidScheduleMode: mode,
        notificationDetails: ReminderNotifications.refill(r.body),
      );
    }
    for (final s in snoozes) {
      await scheduleReminder(_plugin, s.id, s.payload);
    }
  }

  /// "Time for Napa" / "Time for 3 medicines", one line per medicine.
  static (String, List<String>) _texts(PlannedReminder p) {
    final time = DateFormat.jm().format(p.at);
    final meds = p.medications;
    final title = meds.length == 1 ? 'Time for ${meds.first.name}' : 'Time for ${meds.length} medicines';
    final lines = [
      for (final m in meds)
        meds.length == 1
            ? 'Take ${MedicineLabels.detail(m)} · $time'
            : '${m.name}: ${MedicineLabels.detail(m)}',
    ];
    return (title, lines);
  }
}
