import 'package:flutter/material.dart';

import '../models/reminder.dart';

class ReminderScheduler {
  static List<DateTime> missedRetryTimes({
    required DateTime dueAt,
    required DateTime now,
    required Duration interval,
    required Duration duration,
    TimeOfDay? windowStart,
    TimeOfDay? windowEnd,
    int maxRetries = 64,
  }) {
    if (interval <= Duration.zero ||
        duration <= Duration.zero ||
        maxRetries <= 0) {
      return [];
    }

    final retryEnd = dueAt.add(duration);
    var retryAt = dueAt.add(interval);
    final results = <DateTime>[];
    var attempts = 0;
    while (!retryAt.isAfter(retryEnd) && attempts < maxRetries) {
      final withinWindow = applyAllowedWindow(retryAt, windowStart, windowEnd);
      if (withinWindow.isAfter(now) &&
          !withinWindow.isAfter(retryEnd) &&
          (results.isEmpty || results.last != withinWindow)) {
        results.add(withinWindow);
      }
      retryAt = retryAt.add(interval);
      attempts++;
    }
    return results;
  }

  static DateTime effectiveDueAt(Reminder reminder) {
    final raw = reminder.nextScheduledAt ?? reminder.scheduledAt;
    if (reminder.type == ReminderType.location) return raw;
    return applyAllowedWindow(
      raw,
      reminder.allowedWindowStart,
      reminder.allowedWindowEnd,
    );
  }

  static Reminder complete(Reminder reminder, {DateTime? completedAt}) {
    final completionTime = completedAt ?? DateTime.now();
    final updatedCompletions = [
      ...reminder.completions,
      ReminderCompletion(
        completedAt: completionTime,
        scheduledAt: effectiveDueAt(reminder),
      ),
    ];

    switch (reminder.type) {
      case ReminderType.fixed:
        return reminder.copyWith(
          lastCompletedAt: completionTime,
          isActive: false,
          completions: updatedCompletions,
        );
      case ReminderType.location:
        return reminder.copyWith(
          lastCompletedAt: completionTime,
          isActive: true,
          completions: updatedCompletions,
        );
      case ReminderType.recurring:
        final interval =
            reminder.recurrenceInterval != null &&
                reminder.recurrenceInterval! > Duration.zero
            ? reminder.recurrenceInterval!
            : const Duration(days: 1);
        final base = reminder.nextScheduledAt ?? reminder.scheduledAt;
        var candidate = base.add(interval);
        if (!candidate.isAfter(completionTime)) {
          final elapsedMicros =
              completionTime.difference(candidate).inMicroseconds;
          final stepMicros = interval.inMicroseconds;
          final missedSteps = (elapsedMicros ~/ stepMicros) + 1;
          candidate = candidate.add(
            Duration(microseconds: missedSteps * stepMicros),
          );
        }
        final next = applyAllowedWindow(
          candidate,
          reminder.allowedWindowStart,
          reminder.allowedWindowEnd,
        );
        return reminder.copyWith(
          lastCompletedAt: completionTime,
          nextScheduledAt: next,
          completions: updatedCompletions,
        );
      case ReminderType.dynamic:
        final interval =
            reminder.recurrenceInterval != null &&
                reminder.recurrenceInterval! > Duration.zero
            ? reminder.recurrenceInterval!
            : const Duration(days: 1);
        final next = applyAllowedWindow(
          completionTime.add(interval),
          reminder.allowedWindowStart,
          reminder.allowedWindowEnd,
        );
        return reminder.copyWith(
          lastCompletedAt: completionTime,
          nextScheduledAt: next,
          completions: updatedCompletions,
        );
    }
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
