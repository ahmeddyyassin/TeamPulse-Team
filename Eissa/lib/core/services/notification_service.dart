import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../models/task.dart';

/// Shared file: changes need team approval.
/// The method bodies were built by work area E (ARCHITECTURE.md section 6).
///
/// Deadline reminders as local notifications on the phone. Reminders are
/// only for tasks assigned to the current user that aren't done.
///
/// No method may throw: a reminder that fails must never stop the app or a
/// task action. Every error is caught and printed for developers.
class NotificationService {
  NotificationService({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;

  /// False until [init] succeeds; scheduling then does nothing.
  bool _ready = false;

  /// Fixed for the MVP: 24 hours and 1 hour before the deadline. A reminder
  /// time that has already passed is skipped. (A settings screen to change
  /// these is postponed.)
  static const reminderOffsets = [Duration(hours: 24), Duration(hours: 1)];

  static const _channel = AndroidNotificationDetails(
    'deadline_reminders',
    'Deadline reminders',
    channelDescription: 'Reminders before the deadlines of your tasks',
    importance: Importance.high,
    priority: Priority.high,
  );

  /// Called once in main.dart, before the app starts: sets up the plugin
  /// and the phone's time zone, and asks for notification permission
  /// (Android 13+).
  Future<void> init() async {
    try {
      tz_data.initializeTimeZones();
      final zone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zone.identifier));
    } catch (error) {
      // Unknown zone name: times are then worked out in UTC, which still
      // fires at the right moment because deadlines are stored in UTC.
      debugPrint('NotificationService: time zone not set ($error)');
    }
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        ),
      );
      _ready = true;
      await _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
    } catch (error) {
      debugPrint('NotificationService: notifications unavailable ($error)');
    }
  }

  /// Whether the user allowed notifications, or null if unknown.
  Future<bool?> notificationsAllowed() async {
    try {
      return await _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.areNotificationsEnabled();
    } catch (_) {
      return null;
    }
  }

  /// The moments to remind about a deadline: [reminderOffsets] before it,
  /// leaving out any that are already past.
  static List<DateTime> reminderTimes(DateTime dueDate, {DateTime? now}) {
    final current = now ?? DateTime.now();
    return [
      for (final offset in reminderOffsets)
        if (dueDate.subtract(offset).isAfter(current)) dueDate.subtract(offset),
    ];
  }

  /// Notification ids must be whole numbers, but task ids are uuids. This
  /// turns a task id plus a reminder slot (0 = 24 h, 1 = 1 h) into a stable
  /// positive number. It's the only place that does this.
  ///
  /// Uses the FNV-1a hash, because String.hashCode can change between runs.
  static int notificationId(String taskId, int slot) {
    var hash = 0x811c9dc5;
    for (final unit in taskId.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    // 30 bits for the task, times 2 slots, stays below Android's int limit.
    return (hash & 0x3fffffff) * reminderOffsets.length + slot;
  }

  /// Schedules the reminders for one task, replacing any old ones.
  Future<void> scheduleDeadlineReminders(Task task) async {
    await cancelReminders(task.id);
    if (!_ready || task.status == TaskStatus.done) return;
    try {
      for (var slot = 0; slot < reminderOffsets.length; slot++) {
        final at = task.dueDate.subtract(reminderOffsets[slot]);
        if (!at.isAfter(DateTime.now())) continue;
        final hours = reminderOffsets[slot].inHours;
        await _plugin.zonedSchedule(
          id: notificationId(task.id, slot),
          scheduledDate: tz.TZDateTime.from(at, tz.local),
          notificationDetails: const NotificationDetails(android: _channel),
          // Inexact alarms: may arrive a few minutes late, but need no
          // extra permission (ARCHITECTURE.md section 6).
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          title: 'Deadline in $hours ${hours == 1 ? 'hour' : 'hours'}',
          body: '"${task.title}" is due soon.',
          payload: task.id,
        );
      }
    } catch (error) {
      debugPrint('NotificationService: reminder not scheduled ($error)');
    }
  }

  /// Cancels a task's reminders, for example when it's done or deleted.
  Future<void> cancelReminders(String taskId) async {
    if (!_ready) return;
    try {
      for (var slot = 0; slot < reminderOffsets.length; slot++) {
        await _plugin.cancel(id: notificationId(taskId, slot));
      }
    } catch (error) {
      debugPrint('NotificationService: reminder not cancelled ($error)');
    }
  }

  /// Cancels all reminders and schedules fresh ones for [myTasks].
  /// Called when "My tasks" loads.
  Future<void> rescheduleAll(List<Task> myTasks) async {
    if (!_ready) return;
    try {
      await _plugin.cancelAll();
    } catch (error) {
      debugPrint('NotificationService: reminders not cleared ($error)');
    }
    for (final task in myTasks) {
      await scheduleDeadlineReminders(task);
    }
  }
}
