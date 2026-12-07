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
}

class Reminder {
  Reminder({
    required this.id,
    required this.title,
    required this.description,
    required this.type,
    required this.scheduledAt,
    this.recurrenceInterval,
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
  final TimeOfDay? allowedWindowStart;
  final TimeOfDay? allowedWindowEnd;
  final DateTime? lastCompletedAt;
  final DateTime? nextScheduledAt;
  final bool isActive;
  final double? latitude;
  final double? longitude;
  final double? triggerRadiusMeters;
  final List<ReminderCompletion> completions;

  Reminder copyWith({
    String? title,
    String? description,
    ReminderType? type,
    DateTime? scheduledAt,
    Duration? recurrenceInterval,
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
