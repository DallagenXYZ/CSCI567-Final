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

    if (startMinutes == endMinutes && scheduledMinutes == startMinutes) {
      return scheduled;
    }

    if (startMinutes < endMinutes &&
        scheduledMinutes >= startMinutes &&
        scheduledMinutes <= endMinutes) {
      return scheduled;
    }

    if (startMinutes > endMinutes &&
        (scheduledMinutes >= startMinutes || scheduledMinutes <= endMinutes)) {
      return scheduled;
    }

    final goesToNextDay =
        (startMinutes < endMinutes && scheduledMinutes > endMinutes) ||
        (startMinutes == endMinutes && scheduledMinutes > startMinutes);
    final targetDate = goesToNextDay
        ? DateTime(scheduled.year, scheduled.month, scheduled.day + 1)
        : scheduled;
    return DateTime(
      targetDate.year,
      targetDate.month,
      targetDate.day,
      windowStart.hour,
      windowStart.minute,
    );
  }
}
