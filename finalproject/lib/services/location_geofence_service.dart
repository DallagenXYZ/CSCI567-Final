import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:native_geofence/native_geofence.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/reminder.dart';
import 'reminder_notification_service.dart';

@pragma('vm:entry-point')
Future<void> handleGeofenceEvent(GeofenceCallbackParams params) async {
  if (params.event != GeofenceEvent.enter) return;

  final notifications = FlutterLocalNotificationsPlugin();
  await notifications.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    ),
  );
  for (final geofence in params.geofences) {
    final preferences = await SharedPreferences.getInstance();
    final reminderTitle =
        preferences.getString('geofence_title_${geofence.id}') ??
        'Nearby reminder';
    await notifications.show(
      id: _notificationId(geofence.id),
      title: reminderTitle,
      body: 'You are near the location for this reminder.',
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'easy_reminders_location',
          'Location reminders',
          channelDescription: 'Alerts when you enter a reminder location.',
          importance: Importance.high,
          priority: Priority.high,
          actions: [
            AndroidNotificationAction(
              ReminderNotificationService.completeReminderActionId,
              'Mark complete',
              showsUserInterface: true,
            ),
          ],
        ),
      ),
      payload: geofence.id,
    );
  }
}

int _notificationId(String value) {
  var hash = 0x811c9dc5;
  for (final unit in value.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0x7fffffff;
  }
  return hash;
}

class LocationGeofenceService {
  LocationGeofenceService._();

  static final LocationGeofenceService instance = LocationGeofenceService._();

  bool _initialized = false;
  bool _permissionGranted = false;
  String? _error;

  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  bool get permissionGranted => _permissionGranted;
  String? get error => _error;

  Future<void> initialize() async {
    if (!isSupported || _initialized) return;
    try {
      final manager = NativeGeofenceManager.instance;
      await manager.initialize();
      _initialized = true;
      await manager.reCreateAfterReboot();
      await refreshPermissionStatus();
    } on NativeGeofenceException catch (error) {
      _error =
          'Location reminders could not initialize: '
          '${error.message ?? error.code.name}.';
    } on PlatformException catch (error) {
      _error =
          'Location reminders could not initialize: '
          '${error.message ?? error.code}.';
    }
  }

  Future<void> refreshPermissionStatus() async {
    if (!isSupported) return;
    try {
      final foreground = await Permission.locationWhenInUse.status;
      final background = await Permission.locationAlways.status;
      _permissionGranted = foreground.isGranted && background.isGranted;
    } on PlatformException catch (error) {
      _permissionGranted = false;
      _error =
          'Could not check location permission: ${error.message ?? error.code}.';
    } on MissingPluginException catch (error) {
      _permissionGranted = false;
      _error = 'Location permissions are unavailable: ${error.message}.';
    }
  }

  Future<bool> requestPermissions() async {
    if (!isSupported) return false;
    await initialize();
    if (!_initialized) return false;
    _error = null;
    try {
      final foreground = await Permission.locationWhenInUse.request();
      if (!foreground.isGranted) {
        _permissionGranted = false;
        _error = foreground.isPermanentlyDenied
            ? 'Location access is blocked. Enable it in Android app settings.'
            : 'Foreground location permission is required for geofences.';
        return false;
      }

      final background = await Permission.locationAlways.request();
      if (!background.isGranted) {
        _permissionGranted = false;
        _error = background.isPermanentlyDenied
            ? 'Allow background location in Android app settings to use geofences.'
            : 'Background location permission is required for geofences.';
        return false;
      }
      _permissionGranted = true;
      return true;
    } on PlatformException catch (error) {
      _permissionGranted = false;
      _error =
          'Could not request location access: ${error.message ?? error.code}.';
      return false;
    } on MissingPluginException catch (error) {
      _permissionGranted = false;
      _error = 'Location permissions are unavailable: ${error.message}.';
      return false;
    }
  }

  Future<void> syncGeofences(Iterable<Reminder> reminders) async {
    if (!isSupported || !_initialized) return;
    await refreshPermissionStatus();
    if (!_permissionGranted) return;
    _error = null;

    try {
      final manager = NativeGeofenceManager.instance;
      final locationReminders = reminders
          .where(
            (reminder) =>
                reminder.isActive &&
                reminder.type == ReminderType.location &&
                reminder.latitude != null &&
                reminder.longitude != null &&
                reminder.triggerRadiusMeters != null,
          )
          .toList();
      final desiredIds = locationReminders
          .map((reminder) => reminder.id)
          .toSet();
      final registeredGeofences = await manager.getRegisteredGeofences();
      final registeredById = {
        for (final geofence in registeredGeofences) geofence.id: geofence,
      };

      for (final registeredId in registeredById.keys) {
        if (!desiredIds.contains(registeredId)) {
          await manager.removeGeofenceById(registeredId);
        }
      }

      final preferences = await SharedPreferences.getInstance();
      for (final registeredId in registeredById.keys) {
        if (!desiredIds.contains(registeredId)) {
          await preferences.remove('geofence_title_$registeredId');
        }
      }

      for (final reminder in locationReminders) {
        final latitude = reminder.latitude!;
        final longitude = reminder.longitude!;
        final radius = reminder.triggerRadiusMeters!;
        final location = Location(latitude: latitude, longitude: longitude);
        if (!location.isValid || radius < 100 || radius > 10000) {
          if (registeredById.containsKey(reminder.id)) {
            await manager.removeGeofenceById(reminder.id);
          }
          await preferences.remove('geofence_title_${reminder.id}');
          _error = 'Invalid location or radius for "${reminder.title}".';
          continue;
        }
        final registered = registeredById[reminder.id];
        if (registered != null &&
            registered.location.latitude == latitude &&
            registered.location.longitude == longitude &&
            registered.radiusMeters == radius) {
          await preferences.setString(
            'geofence_title_${reminder.id}',
            reminder.title,
          );
          continue;
        }
        if (registered != null) {
          await manager.removeGeofenceById(reminder.id);
        }
        await preferences.setString(
          'geofence_title_${reminder.id}',
          reminder.title,
        );
        await manager.createGeofence(
          Geofence(
            id: reminder.id,
            location: location,
            radiusMeters: radius,
            triggers: const {GeofenceEvent.enter},
            iosSettings: const IosGeofenceSettings(),
            androidSettings: const AndroidGeofenceSettings(
              initialTriggers: {GeofenceEvent.enter},
              notificationResponsiveness: Duration(minutes: 2),
            ),
          ),
          handleGeofenceEvent,
        );
      }
    } on NativeGeofenceException catch (error) {
      _error =
          'Could not synchronize location reminders: '
          '${error.message ?? error.code.name}.';
    } on PlatformException catch (error) {
      _error =
          'Could not synchronize location reminders: '
          '${error.message ?? error.code}.';
    } on MissingPluginException catch (error) {
      _error = 'Location reminders are unavailable: ${error.message}.';
    }
  }

  Future<void> removeGeofence(String reminderId) async {
    if (!isSupported || !_initialized) return;
    try {
      await NativeGeofenceManager.instance.removeGeofenceById(reminderId);
    } on NativeGeofenceException catch (error) {
      _error =
          'Could not remove location reminder: '
          '${error.message ?? error.code.name}.';
      return;
    } on PlatformException catch (error) {
      _error =
          'Could not remove location reminder: '
          '${error.message ?? error.code}.';
      return;
    } on MissingPluginException catch (error) {
      _error = 'Location reminders are unavailable: ${error.message}.';
      return;
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove('geofence_title_$reminderId');
  }
}
