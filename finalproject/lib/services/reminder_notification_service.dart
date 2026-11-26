import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as timezone_data;
import 'package:timezone/timezone.dart' as timezone;

import '../models/reminder.dart';
import 'reminder_scheduler.dart';

class ReminderNotificationService {
  ReminderNotificationService._();

  static final ReminderNotificationService instance =
      ReminderNotificationService._();

  static const _channelId = 'easy_reminders';
  static const _channelName = 'Reminder alerts';
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  bool _notificationsEnabled = false;
  bool _exactAlarmsEnabled = false;

  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  bool get notificationsEnabled => _notificationsEnabled;
  bool get exactAlarmsEnabled => _exactAlarmsEnabled;

  Future<void> initialize() async {
    if (!isSupported || _initialized) return;

    timezone_data.initializeTimeZones();
    final localTimezone = await FlutterTimezone.getLocalTimezone();
    timezone.setLocalLocation(timezone.getLocation(localTimezone.identifier));

    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
    _initialized = true;
    await refreshPermissionStatus();
  }

  Future<void> refreshPermissionStatus() async {
    if (!isSupported || !_initialized) return;
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return;
    _notificationsEnabled = await android.areNotificationsEnabled() ?? false;
    _exactAlarmsEnabled =
        await android.canScheduleExactNotifications() ?? false;
  }

  Future<bool> requestPermissions() async {
    if (!isSupported) return false;
    await initialize();
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return false;

    _notificationsEnabled =
        await android.requestNotificationsPermission() ?? false;
    if (_notificationsEnabled) {
      _exactAlarmsEnabled =
          await android.requestExactAlarmsPermission() ?? false;
    }
    return _notificationsEnabled;
  }

  Future<void> scheduleReminder(Reminder reminder) async {
    if (!isSupported || !_initialized || !_notificationsEnabled) return;
    if (!reminder.isActive || reminder.type == ReminderType.location) {
      await cancelReminder(reminder.id);
      return;
    }

    final scheduledAt = reminder.nextScheduledAt ?? reminder.scheduledAt;
    final withinWindow = ReminderScheduler.applyAllowedWindow(
      scheduledAt,
      reminder.allowedWindowStart,
      reminder.allowedWindowEnd,
    );
    if (!withinWindow.isAfter(DateTime.now())) return;

    await _plugin.zonedSchedule(
      id: _notificationId(reminder.id),
      title: reminder.title,
      body: reminder.description.isEmpty
          ? 'Your reminder is due.'
          : reminder.description,
      scheduledDate: timezone.TZDateTime.from(withinWindow, timezone.local),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: 'Scheduled alerts for your reminders.',
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
      androidScheduleMode: _exactAlarmsEnabled
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      payload: reminder.id,
    );
  }

  Future<void> cancelReminder(String reminderId) async {
    if (!isSupported || !_initialized) return;
    await _plugin.cancel(id: _notificationId(reminderId));
  }

  Future<void> syncReminders(Iterable<Reminder> reminders) async {
    if (!isSupported || !_initialized || !_notificationsEnabled) return;
    for (final reminder in reminders) {
      await scheduleReminder(reminder);
    }
  }

  int _notificationId(String value) {
    var hash = 0x811c9dc5;
    for (final unit in value.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0x7fffffff;
    }
    return hash;
  }
}
