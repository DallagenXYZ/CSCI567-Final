import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/reminder.dart';

class ReminderScheduler {
  static const double dynamicNudgeFactor = 0.25;
  static const Duration maxDynamicNudge = Duration(hours: 1);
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
        final candidate = _nextRecurringAfter(base, interval, completionTime);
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
        final base = effectiveDueAt(reminder);
        final candidate = _nudgedDynamicNext(
          base: base,
          interval: interval,
          completionTime: completionTime,
        );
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
    }
  }

  static DateTime _nextRecurringAfter(
    DateTime base,
    Duration interval,
    DateTime after,
  ) {
    var candidate = base.add(interval);
    if (!candidate.isAfter(after)) {
      final elapsedMicros = after.difference(candidate).inMicroseconds;
      final stepMicros = interval.inMicroseconds;
      final missedSteps = (elapsedMicros ~/ stepMicros) + 1;
      candidate = candidate.add(
        Duration(microseconds: missedSteps * stepMicros),
      );
    }
    return candidate;
  }

  static DateTime _nudgedDynamicNext({
    required DateTime base,
    required Duration interval,
    required DateTime completionTime,
  }) {
    final anchoredNext = _nextRecurringAfter(base, interval, completionTime);
    final intervalMicros = interval.inMicroseconds;
    final halfIntervalMicros = intervalMicros ~/ 2;
    var offsetMicros =
        completionTime.difference(base).inMicroseconds % intervalMicros;
    if (offsetMicros > halfIntervalMicros) {
      offsetMicros -= intervalMicros;
    }
    final rawNudgeMicros = (offsetMicros * dynamicNudgeFactor).round();
    final maxNudgeMicros = math.min(
      maxDynamicNudge.inMicroseconds,
      intervalMicros ~/ 4,
    );
    final clampedNudgeMicros = rawNudgeMicros.clamp(
      -maxNudgeMicros,
      maxNudgeMicros,
    );
    final nudgeMinutes =
        (clampedNudgeMicros / Duration.microsecondsPerMinute).round();
    var candidate = anchoredNext.add(Duration(minutes: nudgeMinutes));
    if (!candidate.isAfter(completionTime)) {
      candidate = candidate.add(interval);
    }
    return candidate;
  }

  static ({DateTime start, DateTime end})? activeAllowedWindow(
    DateTime now,
    TimeOfDay? windowStart,
    TimeOfDay? windowEnd,
  ) {
    if (windowStart == null || windowEnd == null) return null;
    final startMinutes = windowStart.hour * 60 + windowStart.minute;
    final endMinutes = windowEnd.hour * 60 + windowEnd.minute;
    final nowMinutes = now.hour * 60 + now.minute;

    if (startMinutes == endMinutes) {
      if (nowMinutes != startMinutes) return null;
      return (
        start: DateTime(
          now.year,
          now.month,
          now.day,
          windowStart.hour,
          windowStart.minute,
        ),
        end: DateTime(
          now.year,
          now.month,
          now.day,
          windowEnd.hour,
          windowEnd.minute,
          59,
          999,
          999,
        ),
      );
    }

    if (startMinutes < endMinutes) {
      if (nowMinutes < startMinutes || nowMinutes > endMinutes) return null;
      return (
        start: DateTime(
          now.year,
          now.month,
          now.day,
          windowStart.hour,
          windowStart.minute,
        ),
        end: DateTime(
          now.year,
          now.month,
          now.day,
          windowEnd.hour,
          windowEnd.minute,
          59,
          999,
          999,
        ),
      );
    }

    if (nowMinutes >= startMinutes) {
      return (
        start: DateTime(
          now.year,
          now.month,
          now.day,
          windowStart.hour,
          windowStart.minute,
        ),
        end: DateTime(
          now.year,
          now.month,
          now.day + 1,
          windowEnd.hour,
          windowEnd.minute,
          59,
          999,
          999,
        ),
      );
    }

    if (nowMinutes <= endMinutes) {
      return (
        start: DateTime(
          now.year,
          now.month,
          now.day - 1,
          windowStart.hour,
          windowStart.minute,
        ),
        end: DateTime(
          now.year,
          now.month,
          now.day,
          windowEnd.hour,
          windowEnd.minute,
          59,
          999,
          999,
        ),
      );
    }

    return null;
  }

  static bool shouldNotifyOnUnlock(Reminder reminder, DateTime now) {
    if (!reminder.isActive || reminder.type == ReminderType.location) {
      return false;
    }
    final window = activeAllowedWindow(
      now,
      reminder.allowedWindowStart,
      reminder.allowedWindowEnd,
    );
    if (window == null) return false;
    final dueAt = effectiveDueAt(reminder);
    if (dueAt.isAfter(window.end)) return false;
    if (reminder.lastCompletedAt != null &&
        !reminder.lastCompletedAt!.isBefore(window.start)) {
      return false;
    }
    return true;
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
