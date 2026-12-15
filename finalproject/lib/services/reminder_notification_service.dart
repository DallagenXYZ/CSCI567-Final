import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
  static const completeReminderActionId = 'complete_reminder';
  static const _deviceStateChannel = MethodChannel(
    'easy_reminders/device_state',
  );
  static const _unlockNotifiedPrefix = 'unlock_notified_';
  static const _reminderNotificationDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: 'Scheduled alerts',
      importance: Importance.high,
      priority: Priority.high,
      actions: [
        AndroidNotificationAction(
          completeReminderActionId,
          'Complete',
          showsUserInterface: true,
        ),
      ],
    ),
  );
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  bool _notificationsEnabled = false;
  bool _exactAlarmsEnabled = false;
  Future<void> Function(String reminderId)? _onCompleteReminder;
  Future<void> Function()? _onDeviceUnlocked;
  NotificationResponse? _pendingNotificationResponse;

  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  bool get notificationsEnabled => _notificationsEnabled;
  bool get exactAlarmsEnabled => _exactAlarmsEnabled;

  @visibleForTesting
  static Set<int> staleNotificationIds({
    required Iterable<({int id, String? payload})> scheduledNotifications,
    required Set<String> activeReminderIds,
  }) {
    return scheduledNotifications
        .where(
          (notification) =>
              notification.payload != null &&
              !activeReminderIds.contains(notification.payload),
        )
        .map((notification) => notification.id)
        .toSet();
  }

  Future<void> initialize() async {
    if (!isSupported || _initialized) return;

    timezone_data.initializeTimeZones();
    final localTimezone = await FlutterTimezone.getLocalTimezone();
    timezone.setLocalLocation(timezone.getLocation(localTimezone.identifier));

    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
      onDidReceiveNotificationResponse: _handleNotificationResponse,
    );
    _deviceStateChannel.setMethodCallHandler((call) async {
      if (call.method == 'onDeviceUnlocked') {
        await _onDeviceUnlocked?.call();
      }
    });
    _initialized = true;
    await refreshPermissionStatus();
    final launchDetails = await _plugin.getNotificationAppLaunchDetails();
    if (launchDetails?.didNotificationLaunchApp ?? false) {
      final response = launchDetails?.notificationResponse;
      if (response != null) _handleNotificationResponse(response);
    }
  }

  void setOnDeviceUnlocked(Future<void> Function()? handler) {
    _onDeviceUnlocked = handler;
  }

  Future<bool> isDeviceUnlocked() async {
    if (!isSupported) return false;
    try {
      return await _deviceStateChannel.invokeMethod<bool>(
            'isDeviceUnlocked',
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  void setOnCompleteReminder(
    Future<void> Function(String reminderId)? handler,
  ) {
    _onCompleteReminder = handler;
    if (handler == null) return;
    final pendingResponse = _pendingNotificationResponse;
    if (pendingResponse == null) return;
    _pendingNotificationResponse = null;
    _handleNotificationResponse(pendingResponse);
  }

  void _handleNotificationResponse(NotificationResponse response) {
    if (response.actionId != completeReminderActionId ||
        response.payload == null) {
      return;
    }
    final handler = _onCompleteReminder;
    if (handler == null) {
      _pendingNotificationResponse = response;
      return;
    }
    unawaited(handler(response.payload!));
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

  Future<void> scheduleReminder(
    Reminder reminder, {
    bool? deviceUnlocked,
  }) async {
    if (!isSupported || !_initialized || !_notificationsEnabled) return;
    if (!reminder.isActive || reminder.type == ReminderType.location) {
      await cancelReminder(reminder.id);
      return;
    }

    final now = DateTime.now();
    final dueAt = ReminderScheduler.effectiveDueAt(reminder);
    final unlocked = deviceUnlocked ?? await isDeviceUnlocked();
    if (unlocked && ReminderScheduler.shouldNotifyOnUnlock(reminder, now)) {
      final preferences = await SharedPreferences.getInstance();
      final key = '$_unlockNotifiedPrefix${reminder.id}';
      if (preferences.getInt(key) == dueAt.millisecondsSinceEpoch) {
        return;
      }

      await cancelReminder(reminder.id);
      await preferences.setInt(key, dueAt.millisecondsSinceEpoch);
      await _plugin.show(
        id: _notificationId(reminder.id),
        title: reminder.title,
        body: reminder.description.isEmpty
            ? 'Your reminder is due.'
            : reminder.description,
        notificationDetails: _reminderNotificationDetails,
        payload: reminder.id,
      );

      final retryInterval = reminder.missedRetryInterval;
      final retryDuration = reminder.missedRetryDuration;
      if (retryInterval != null && retryDuration != null) {
        final retryTimes = ReminderScheduler.missedRetryTimes(
          dueAt: now,
          now: now,
          interval: retryInterval,
          duration: retryDuration,
          windowStart: reminder.allowedWindowStart,
          windowEnd: reminder.allowedWindowEnd,
        );
        for (final (index, scheduledAt) in retryTimes.indexed) {
          await _zonedScheduleReminder(
            id: _notificationId('${reminder.id}:retry:$index'),
            title: reminder.title,
            body: 'Missed reminder: ${reminder.title}',
            scheduledAt: scheduledAt,
            payload: reminder.id,
          );
        }
      }
      return;
    }

    await cancelReminder(reminder.id);
    final notificationTimes = <({DateTime scheduledAt, bool retry})>[];

    if (dueAt.isAfter(now)) {
      notificationTimes.add((scheduledAt: dueAt, retry: false));
    }

    final retryInterval = reminder.missedRetryInterval;
    final retryDuration = reminder.missedRetryDuration;
    if (retryInterval != null && retryDuration != null) {
      notificationTimes.addAll(
        ReminderScheduler.missedRetryTimes(
          dueAt: dueAt,
          now: now,
          interval: retryInterval,
          duration: retryDuration,
          windowStart: reminder.allowedWindowStart,
          windowEnd: reminder.allowedWindowEnd,
        ).map((time) => (scheduledAt: time, retry: true)),
      );
    }

    for (final (index, item) in notificationTimes.indexed) {
      await _zonedScheduleReminder(
        id: item.retry
            ? _notificationId('${reminder.id}:retry:$index')
            : _notificationId(reminder.id),
        title: reminder.title,
        body: item.retry
            ? 'Missed reminder: ${reminder.title}'
            : reminder.description.isEmpty
            ? 'Your reminder is due.'
            : reminder.description,
        scheduledAt: item.scheduledAt,
        payload: reminder.id,
      );
    }
  }

  Future<void> _zonedScheduleReminder({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledAt,
    required String payload,
  }) {
    return _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: timezone.TZDateTime.from(scheduledAt, timezone.local),
      notificationDetails: _reminderNotificationDetails,
      androidScheduleMode: _exactAlarmsEnabled
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      payload: payload,
    );
  }

  Future<void> cancelReminder(String reminderId) async {
    if (!isSupported || !_initialized) return;
    final scheduled = await _plugin.pendingNotificationRequests();
    for (final notification in scheduled) {
      if (notification.payload == reminderId ||
          notification.id == _notificationId(reminderId)) {
        await _plugin.cancel(id: notification.id);
      }
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove('$_unlockNotifiedPrefix$reminderId');
  }

  Future<void> syncReminders(Iterable<Reminder> reminders) async {
    if (!isSupported || !_initialized) return;
    final reminderList = reminders.toList();
    final activeReminderIds = reminderList
        .where(
          (reminder) =>
              reminder.isActive && reminder.type != ReminderType.location,
        )
        .map((reminder) => reminder.id)
        .toSet();
    final scheduledNotifications = await _plugin.pendingNotificationRequests();
    final staleIds = staleNotificationIds(
      scheduledNotifications: scheduledNotifications.map(
        (notification) => (id: notification.id, payload: notification.payload),
      ),
      activeReminderIds: activeReminderIds,
    );
    for (final staleId in staleIds) {
      await _plugin.cancel(id: staleId);
    }

    if (!_notificationsEnabled) return;
    final unlocked = await isDeviceUnlocked();
    for (final reminder in reminderList) {
      await scheduleReminder(reminder, deviceUnlocked: unlocked);
    }
  }

  Future<void> notifyUnlockedWindowReminders(
    Iterable<Reminder> reminders,
  ) async {
    if (!isSupported || !_initialized || !_notificationsEnabled) return;
    if (!await isDeviceUnlocked()) return;
    final now = DateTime.now();
    for (final reminder in reminders) {
      if (ReminderScheduler.shouldNotifyOnUnlock(reminder, now)) {
        await scheduleReminder(reminder, deviceUnlocked: true);
      }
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
