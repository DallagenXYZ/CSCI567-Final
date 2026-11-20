import 'package:flutter/material.dart';

import '../models/reminder.dart';

class ReminderScheduler {
  static Reminder complete(Reminder reminder, {DateTime? completedAt}) {
    final completionTime = completedAt ?? DateTime.now();
    final interval = reminder.recurrenceInterval;
    final next = interval == null
        ? completionTime.add(const Duration(days: 1))
        : completionTime.add(interval);

    return reminder.copyWith(
      lastCompletedAt: completionTime,
      nextScheduledAt: next,
      completions: [
        ...reminder.completions,
        ReminderCompletion(
          completedAt: completionTime,
          scheduledAt: reminder.nextScheduledAt ?? reminder.scheduledAt,
        ),
      ],
    );
  }

  static DateTime applyAllowedWindow(
    DateTime scheduled,
    TimeOfDay? windowStart,
    TimeOfDay? windowEnd,
  ) {
    if (windowStart == null || windowEnd == null) return scheduled;
    final startMinutes = windowStart.hour * 60 + windowStart.minute;
    final endMinutes = windowEnd.hour * 60 + windowEnd.minute;
    final scheduledMinutes = scheduled.hour * 60 + scheduled.minute;

    if (scheduledMinutes >= startMinutes && scheduledMinutes <= endMinutes) {
      return scheduled;
    }

    var clamped = scheduledMinutes;
    if (scheduledMinutes < startMinutes) clamped = startMinutes;
    if (scheduledMinutes > endMinutes) clamped = endMinutes;
    return DateTime(
      scheduled.year,
      scheduled.month,
      scheduled.day,
      clamped ~/ 60,
      clamped % 60,
    );
  }
}
