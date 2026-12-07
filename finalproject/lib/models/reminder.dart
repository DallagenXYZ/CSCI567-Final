import 'package:flutter/material.dart';

enum ReminderType { fixed, recurring, dynamic, location }

extension ReminderTypeLabels on ReminderType {
  String get label {
    switch (this) {
      case ReminderType.fixed:
        return 'Fixed';
      case ReminderType.recurring:
        return 'Recurring';
      case ReminderType.dynamic:
        return 'Dynamic';
      case ReminderType.location:
        return 'Location';
    }
  }
}

class ReminderCompletion {
  const ReminderCompletion({
    required this.completedAt,
    required this.scheduledAt,
  });

  final DateTime completedAt;
  final DateTime scheduledAt;

  Map<String, Object?> toJson() => {
    'completedAt': completedAt.toIso8601String(),
    'scheduledAt': scheduledAt.toIso8601String(),
  };

  factory ReminderCompletion.fromJson(Map<String, Object?> json) {
    return ReminderCompletion(
      completedAt: DateTime.parse(json['completedAt']! as String),
      scheduledAt: DateTime.parse(json['scheduledAt']! as String),
    );
  }
}

class Reminder {
  Reminder({
    required this.id,
    required this.title,
    required this.description,
    required this.type,
    required this.scheduledAt,
    this.recurrenceInterval,
    this.missedRetryInterval,
    this.missedRetryDuration,
    this.allowedWindowStart,
    this.allowedWindowEnd,
    this.lastCompletedAt,
    this.nextScheduledAt,
    this.isActive = true,
    this.latitude,
    this.longitude,
    this.triggerRadiusMeters,
    List<ReminderCompletion>? completions,
  }) : completions = completions ?? [];

  final String id;
  final String title;
  final String description;
  final ReminderType type;
  final DateTime scheduledAt;
  final Duration? recurrenceInterval;
  final Duration? missedRetryInterval;
  final Duration? missedRetryDuration;
  final TimeOfDay? allowedWindowStart;
  final TimeOfDay? allowedWindowEnd;
  final DateTime? lastCompletedAt;
  final DateTime? nextScheduledAt;
  final bool isActive;
  final double? latitude;
  final double? longitude;
  final double? triggerRadiusMeters;
  final List<ReminderCompletion> completions;

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'description': description,
    'type': type.name,
    'scheduledAt': scheduledAt.toIso8601String(),
    'recurrenceIntervalHours': recurrenceInterval?.inHours,
    'missedRetryIntervalMinutes': missedRetryInterval?.inMinutes,
    'missedRetryDurationMinutes': missedRetryDuration?.inMinutes,
    'allowedWindowStart': allowedWindowStart == null
        ? null
        : '${allowedWindowStart!.hour}:${allowedWindowStart!.minute}',
    'allowedWindowEnd': allowedWindowEnd == null
        ? null
        : '${allowedWindowEnd!.hour}:${allowedWindowEnd!.minute}',
    'lastCompletedAt': lastCompletedAt?.toIso8601String(),
    'nextScheduledAt': nextScheduledAt?.toIso8601String(),
    'isActive': isActive,
    'latitude': latitude,
    'longitude': longitude,
    'triggerRadiusMeters': triggerRadiusMeters,
    'completions': completions
        .map((completion) => completion.toJson())
        .toList(),
  };

  factory Reminder.fromJson(Map<String, Object?> json) {
    TimeOfDay? parseTime(Object? value) {
      if (value is! String) return null;
      final parts = value.split(':');
      if (parts.length != 2) return null;
      return TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
    }

    final intervalHours = json['recurrenceIntervalHours'] as int?;
    final retryIntervalMinutes = json['missedRetryIntervalMinutes'] as int?;
    final retryDurationMinutes = json['missedRetryDurationMinutes'] as int?;
    return Reminder(
      id: json['id']! as String,
      title: json['title']! as String,
      description: json['description']! as String,
      type: ReminderType.values.byName(json['type']! as String),
      scheduledAt: DateTime.parse(json['scheduledAt']! as String),
      recurrenceInterval: intervalHours == null
          ? null
          : Duration(hours: intervalHours),
      missedRetryInterval: retryIntervalMinutes == null
          ? null
          : Duration(minutes: retryIntervalMinutes),
      missedRetryDuration: retryDurationMinutes == null
          ? null
          : Duration(minutes: retryDurationMinutes),
      allowedWindowStart: parseTime(json['allowedWindowStart']),
      allowedWindowEnd: parseTime(json['allowedWindowEnd']),
      lastCompletedAt: json['lastCompletedAt'] == null
          ? null
          : DateTime.parse(json['lastCompletedAt']! as String),
      nextScheduledAt: json['nextScheduledAt'] == null
          ? null
          : DateTime.parse(json['nextScheduledAt']! as String),
      isActive: json['isActive'] as bool? ?? true,
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      triggerRadiusMeters: (json['triggerRadiusMeters'] as num?)?.toDouble(),
      completions: (json['completions'] as List<Object?>? ?? [])
          .map(
            (value) =>
                ReminderCompletion.fromJson(value! as Map<String, Object?>),
          )
          .toList(),
    );
  }

  Reminder copyWith({
    String? title,
    String? description,
    ReminderType? type,
    DateTime? scheduledAt,
    Duration? recurrenceInterval,
    Duration? missedRetryInterval,
    Duration? missedRetryDuration,
    TimeOfDay? allowedWindowStart,
    TimeOfDay? allowedWindowEnd,
    DateTime? lastCompletedAt,
    DateTime? nextScheduledAt,
    bool? isActive,
    double? latitude,
    double? longitude,
    double? triggerRadiusMeters,
    List<ReminderCompletion>? completions,
  }) {
    return Reminder(
      id: id,
      title: title ?? this.title,
      description: description ?? this.description,
      type: type ?? this.type,
      scheduledAt: scheduledAt ?? this.scheduledAt,
      recurrenceInterval: recurrenceInterval ?? this.recurrenceInterval,
      missedRetryInterval: missedRetryInterval ?? this.missedRetryInterval,
      missedRetryDuration: missedRetryDuration ?? this.missedRetryDuration,
      allowedWindowStart: allowedWindowStart ?? this.allowedWindowStart,
      allowedWindowEnd: allowedWindowEnd ?? this.allowedWindowEnd,
      lastCompletedAt: lastCompletedAt ?? this.lastCompletedAt,
      nextScheduledAt: nextScheduledAt ?? this.nextScheduledAt,
      isActive: isActive ?? this.isActive,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      triggerRadiusMeters: triggerRadiusMeters ?? this.triggerRadiusMeters,
      completions: completions ?? this.completions,
    );
  }
}
