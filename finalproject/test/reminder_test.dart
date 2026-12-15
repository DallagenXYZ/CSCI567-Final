import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:finalproject/models/reminder.dart';
import 'package:finalproject/services/reminder_repository.dart';
import 'package:finalproject/services/reminder_scheduler.dart';
import 'package:finalproject/services/reminder_notification_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('scheduler nudges dynamic reminders toward completion time', () {
    final completedAt = DateTime(2026, 12, 6, 10);
    final reminder = Reminder(
      id: 'water',
      title: 'Drink water',
      description: '',
      type: ReminderType.dynamic,
      scheduledAt: DateTime(2026, 12, 6, 9),
      recurrenceInterval: const Duration(hours: 2),
    );

    final completed = ReminderScheduler.complete(
      reminder,
      completedAt: completedAt,
    );

    expect(completed.nextScheduledAt, DateTime(2026, 12, 6, 11, 15));
    expect(completed.lastCompletedAt, completedAt);
    expect(completed.completions, hasLength(1));
  });

  test('scheduler moves an out-of-window reminder to the next window', () {
    final scheduled = DateTime(2026, 12, 6, 12);
    final adjusted = ReminderScheduler.applyAllowedWindow(
      scheduled,
      const TimeOfDay(hour: 7, minute: 0),
      const TimeOfDay(hour: 10, minute: 0),
    );

    expect(adjusted, DateTime(2026, 12, 7, 7));
  });

  test('scheduler preserves times inside an overnight window', () {
    final scheduled = DateTime(2026, 12, 6, 23);
    final adjusted = ReminderScheduler.applyAllowedWindow(
      scheduled,
      const TimeOfDay(hour: 20, minute: 0),
      const TimeOfDay(hour: 5, minute: 0),
    );

    expect(adjusted, scheduled);
  });

  test(
    'missed retries are bounded, future-only, and within the retry period',
    () {
      final dueAt = DateTime(2026, 12, 6, 8);
      final retries = ReminderScheduler.missedRetryTimes(
        dueAt: dueAt,
        now: dueAt,
        interval: const Duration(minutes: 15),
        duration: const Duration(hours: 1),
      );

      expect(retries, [
        dueAt.add(const Duration(minutes: 15)),
        dueAt.add(const Duration(minutes: 30)),
        dueAt.add(const Duration(minutes: 45)),
        dueAt.add(const Duration(hours: 1)),
      ]);
    },
  );

  test('missed retry scheduler stops after retry window and caps alerts', () {
    final dueAt = DateTime(2026, 12, 6, 8);
    final retries = ReminderScheduler.missedRetryTimes(
      dueAt: dueAt,
      now: dueAt.add(const Duration(minutes: 35)),
      interval: const Duration(minutes: 15),
      duration: const Duration(hours: 1),
    );

    expect(retries, [
      dueAt.add(const Duration(minutes: 45)),
      dueAt.add(const Duration(hours: 1)),
    ]);

    final capped = ReminderScheduler.missedRetryTimes(
      dueAt: dueAt,
      now: dueAt,
      interval: const Duration(minutes: 1),
      duration: const Duration(hours: 3),
      maxRetries: 5,
    );
    expect(capped, hasLength(5));
  });

  test('repository persists and restores reminders', () async {
    SharedPreferences.setMockInitialValues({});
    final repository = await ReminderRepository.create();
    final reminder = Reminder(
      id: 'walk',
      title: 'Morning walk',
      description: 'Walk around the block',
      type: ReminderType.recurring,
      scheduledAt: DateTime(2026, 12, 7, 8),
      recurrenceInterval: const Duration(hours: 24),
      missedRetryInterval: const Duration(minutes: 30),
      missedRetryDuration: const Duration(hours: 4),
      allowedWindowStart: const TimeOfDay(hour: 7, minute: 0),
      allowedWindowEnd: const TimeOfDay(hour: 10, minute: 0),
    );

    await repository.save([reminder]);
    final restoredRepository = await ReminderRepository.create();
    final restored = restoredRepository.load();

    expect(restored, hasLength(1));
    expect(restored.single.title, 'Morning walk');
    expect(restored.single.type, ReminderType.recurring);
    expect(restored.single.allowedWindowStart?.hour, 7);
    expect(restored.single.missedRetryInterval, const Duration(minutes: 30));
    expect(restored.single.missedRetryDuration, const Duration(hours: 4));
  });

  test('reminder JSON restores numeric location fields', () {
    final reminder = Reminder.fromJson({
      'id': 'location',
      'title': 'Visit library',
      'description': '',
      'type': 'location',
      'scheduledAt': DateTime(2026, 12, 7).toIso8601String(),
      'latitude': 34,
      'longitude': -118.25,
      'triggerRadiusMeters': 250,
    });

    expect(reminder.latitude, 34.0);
    expect(reminder.longitude, -118.25);
    expect(reminder.triggerRadiusMeters, 250.0);
  });

  test('notification sync identifies deleted reminder notifications', () {
    final staleIds = ReminderNotificationService.staleNotificationIds(
      scheduledNotifications: [
        (id: 1, payload: 'kept-reminder'),
        (id: 2, payload: 'deleted-reminder'),
        (id: 3, payload: null),
      ],
      activeReminderIds: {'kept-reminder'},
    );

    expect(staleIds, {2});
  });

  test('completing a fixed reminder marks it inactive without rescheduling', () {
    final scheduledAt = DateTime(2026, 12, 6, 9);
    final completedAt = DateTime(2026, 12, 6, 10);
    final reminder = Reminder(
      id: 'once',
      title: 'Pay rent',
      description: '',
      type: ReminderType.fixed,
      scheduledAt: scheduledAt,
      nextScheduledAt: scheduledAt,
    );

    final completed = ReminderScheduler.complete(
      reminder,
      completedAt: completedAt,
    );

    expect(completed.isActive, isFalse);
    expect(completed.nextScheduledAt, scheduledAt);
    expect(completed.lastCompletedAt, completedAt);
    expect(completed.completions, hasLength(1));
    expect(completed.completions.single.scheduledAt, scheduledAt);
  });

  test('completing a recurring reminder stays anchored to its schedule', () {
    final scheduledAt = DateTime(2026, 12, 6, 8);
    final reminder = Reminder(
      id: 'recurring',
      title: 'Take vitamins',
      description: '',
      type: ReminderType.recurring,
      scheduledAt: scheduledAt,
      nextScheduledAt: scheduledAt,
      recurrenceInterval: const Duration(hours: 24),
    );

    final slightlyLate = ReminderScheduler.complete(
      reminder,
      completedAt: DateTime(2026, 12, 6, 9, 30),
    );
    expect(slightlyLate.nextScheduledAt, DateTime(2026, 12, 7, 8));

    final early = ReminderScheduler.complete(
      reminder,
      completedAt: DateTime(2026, 12, 6, 7, 45),
    );
    expect(early.nextScheduledAt, DateTime(2026, 12, 7, 8));

    final multiIntervalLate = ReminderScheduler.complete(
      reminder,
      completedAt: DateTime(2026, 12, 9, 9, 30),
    );
    expect(multiIntervalLate.nextScheduledAt, DateTime(2026, 12, 10, 8));
  });

  test('completing dynamic and recurring reminders applies allowed window', () {
    final windowStart = const TimeOfDay(hour: 7, minute: 0);
    final windowEnd = const TimeOfDay(hour: 10, minute: 0);

    final dynamicReminder = Reminder(
      id: 'dyn',
      title: 'Stretch',
      description: '',
      type: ReminderType.dynamic,
      scheduledAt: DateTime(2026, 12, 6, 8),
      recurrenceInterval: const Duration(hours: 4),
      allowedWindowStart: windowStart,
      allowedWindowEnd: windowEnd,
    );
    final completedDynamic = ReminderScheduler.complete(
      dynamicReminder,
      completedAt: DateTime(2026, 12, 6, 9),
    );
    expect(completedDynamic.nextScheduledAt, DateTime(2026, 12, 7, 7));

    final recurringReminder = Reminder(
      id: 'rec',
      title: 'Check mail',
      description: '',
      type: ReminderType.recurring,
      scheduledAt: DateTime(2026, 12, 6, 12),
      nextScheduledAt: DateTime(2026, 12, 6, 12),
      recurrenceInterval: const Duration(hours: 24),
      allowedWindowStart: windowStart,
      allowedWindowEnd: windowEnd,
    );
    final completedRecurring = ReminderScheduler.complete(
      recurringReminder,
      completedAt: DateTime(2026, 12, 6, 12, 30),
    );
    expect(completedRecurring.nextScheduledAt, DateTime(2026, 12, 8, 7));
  });

  test('completing a location reminder keeps it active and preserves time', () {
    final scheduledAt = DateTime(2026, 12, 6, 9);
    final completedAt = DateTime(2026, 12, 6, 11);
    final reminder = Reminder(
      id: 'loc',
      title: 'Buy groceries',
      description: '',
      type: ReminderType.location,
      scheduledAt: scheduledAt,
      nextScheduledAt: scheduledAt,
      latitude: 34.0522,
      longitude: -118.2437,
      triggerRadiusMeters: 250,
    );

    final completed = ReminderScheduler.complete(
      reminder,
      completedAt: completedAt,
    );

    expect(completed.isActive, isTrue);
    expect(completed.nextScheduledAt, scheduledAt);
    expect(completed.lastCompletedAt, completedAt);
    expect(completed.completions, hasLength(1));
  });

  test('effectiveDueAt applies window to timed reminders only', () {
    final timed = Reminder(
      id: 'timed',
      title: 'Evening check',
      description: '',
      type: ReminderType.fixed,
      scheduledAt: DateTime(2026, 12, 6, 23, 30),
      allowedWindowStart: const TimeOfDay(hour: 7, minute: 0),
      allowedWindowEnd: const TimeOfDay(hour: 22, minute: 0),
    );
    expect(ReminderScheduler.effectiveDueAt(timed), DateTime(2026, 12, 7, 7));

    final location = Reminder(
      id: 'loc',
      title: 'Store',
      description: '',
      type: ReminderType.location,
      scheduledAt: DateTime(2026, 12, 6, 23, 30),
      allowedWindowStart: const TimeOfDay(hour: 7, minute: 0),
      allowedWindowEnd: const TimeOfDay(hour: 22, minute: 0),
    );
    expect(
      ReminderScheduler.effectiveDueAt(location),
      DateTime(2026, 12, 6, 23, 30),
    );
  });

  test('dynamic nudge adjusts without large time swings', () {
    final baseDue = DateTime(2026, 12, 6, 8);
    final reminder = Reminder(
      id: 'habit',
      title: 'Journal',
      description: '',
      type: ReminderType.dynamic,
      scheduledAt: baseDue,
      nextScheduledAt: baseDue,
      recurrenceInterval: const Duration(hours: 24),
    );

    final late = ReminderScheduler.complete(
      reminder,
      completedAt: DateTime(2026, 12, 6, 10),
    );
    expect(late.nextScheduledAt, DateTime(2026, 12, 7, 8, 30));

    final early = ReminderScheduler.complete(
      reminder,
      completedAt: DateTime(2026, 12, 6, 7),
    );
    expect(early.nextScheduledAt, DateTime(2026, 12, 7, 7, 45));

    final cappedSwing = ReminderScheduler.complete(
      reminder,
      completedAt: DateTime(2026, 12, 6, 18),
    );
    expect(cappedSwing.nextScheduledAt, DateTime(2026, 12, 7, 9));

    final multiDayOverdue = Reminder(
      id: 'habit-late',
      title: 'Journal',
      description: '',
      type: ReminderType.dynamic,
      scheduledAt: DateTime(2026, 12, 1, 8),
      nextScheduledAt: DateTime(2026, 12, 1, 8),
      recurrenceInterval: const Duration(hours: 24),
    );
    final wrapped = ReminderScheduler.complete(
      multiDayOverdue,
      completedAt: DateTime(2026, 12, 6, 12),
    );
    expect(wrapped.nextScheduledAt, DateTime(2026, 12, 7, 9));
  });

  test('dynamic nudge respects allowed notification window', () {
    final reminder = Reminder(
      id: 'dyn-window',
      title: 'Evening wrap-up',
      description: '',
      type: ReminderType.dynamic,
      scheduledAt: DateTime(2026, 12, 6, 21, 50),
      nextScheduledAt: DateTime(2026, 12, 6, 21, 50),
      recurrenceInterval: const Duration(hours: 24),
      allowedWindowStart: const TimeOfDay(hour: 7, minute: 0),
      allowedWindowEnd: const TimeOfDay(hour: 22, minute: 0),
    );

    final completed = ReminderScheduler.complete(
      reminder,
      completedAt: DateTime(2026, 12, 6, 23, 50),
    );
    expect(completed.nextScheduledAt, DateTime(2026, 12, 8, 7));
  });

  test('activeAllowedWindow handles normal and overnight windows', () {
    final normal = ReminderScheduler.activeAllowedWindow(
      DateTime(2026, 12, 6, 9, 30),
      const TimeOfDay(hour: 7, minute: 0),
      const TimeOfDay(hour: 22, minute: 0),
    );
    expect(normal?.start, DateTime(2026, 12, 6, 7));
    expect(normal?.end, DateTime(2026, 12, 6, 22, 0, 59, 999, 999));

    expect(
      ReminderScheduler.activeAllowedWindow(
        DateTime(2026, 12, 6, 23, 0),
        const TimeOfDay(hour: 7, minute: 0),
        const TimeOfDay(hour: 22, minute: 0),
      ),
      isNull,
    );

    final overnightEarly = ReminderScheduler.activeAllowedWindow(
      DateTime(2026, 12, 7, 2, 0),
      const TimeOfDay(hour: 20, minute: 0),
      const TimeOfDay(hour: 5, minute: 0),
    );
    expect(overnightEarly?.start, DateTime(2026, 12, 6, 20));
    expect(overnightEarly?.end, DateTime(2026, 12, 7, 5, 0, 59, 999, 999));

    final overnightEvening = ReminderScheduler.activeAllowedWindow(
      DateTime(2026, 12, 6, 21, 0),
      const TimeOfDay(hour: 20, minute: 0),
      const TimeOfDay(hour: 5, minute: 0),
    );
    expect(overnightEvening?.start, DateTime(2026, 12, 6, 20));
    expect(overnightEvening?.end, DateTime(2026, 12, 7, 5, 0, 59, 999, 999));
  });

  test('shouldNotifyOnUnlock checks window, due date, and completion', () {
    const windowStart = TimeOfDay(hour: 7, minute: 0);
    const windowEnd = TimeOfDay(hour: 22, minute: 0);

    final laterTodayInWindow = Reminder(
      id: 'today',
      title: 'Read',
      description: '',
      type: ReminderType.fixed,
      scheduledAt: DateTime(2026, 12, 6, 20, 0),
      allowedWindowStart: windowStart,
      allowedWindowEnd: windowEnd,
    );
    expect(
      ReminderScheduler.shouldNotifyOnUnlock(
        laterTodayInWindow,
        DateTime(2026, 12, 6, 9, 0),
      ),
      isTrue,
    );
    expect(
      ReminderScheduler.shouldNotifyOnUnlock(
        laterTodayInWindow,
        DateTime(2026, 12, 6, 23, 0),
      ),
      isFalse,
    );

    final overdueInWindow = Reminder(
      id: 'overdue',
      title: 'Overdue task',
      description: '',
      type: ReminderType.fixed,
      scheduledAt: DateTime(2026, 12, 5, 15, 0),
      allowedWindowStart: windowStart,
      allowedWindowEnd: windowEnd,
    );
    expect(
      ReminderScheduler.shouldNotifyOnUnlock(
        overdueInWindow,
        DateTime(2026, 12, 6, 8, 0),
      ),
      isTrue,
    );

    final tomorrowInWindow = Reminder(
      id: 'tomorrow',
      title: 'Tomorrow task',
      description: '',
      type: ReminderType.fixed,
      scheduledAt: DateTime(2026, 12, 7, 9, 0),
      allowedWindowStart: windowStart,
      allowedWindowEnd: windowEnd,
    );
    expect(
      ReminderScheduler.shouldNotifyOnUnlock(
        tomorrowInWindow,
        DateTime(2026, 12, 6, 9, 0),
      ),
      isFalse,
    );

    final alreadyCompletedInWindow = Reminder(
      id: 'completed-today',
      title: 'Hydrate',
      description: '',
      type: ReminderType.dynamic,
      scheduledAt: DateTime(2026, 12, 6, 10, 0),
      nextScheduledAt: DateTime(2026, 12, 6, 11, 0),
      lastCompletedAt: DateTime(2026, 12, 6, 8, 0),
      allowedWindowStart: windowStart,
      allowedWindowEnd: windowEnd,
    );
    expect(
      ReminderScheduler.shouldNotifyOnUnlock(
        alreadyCompletedInWindow,
        DateTime(2026, 12, 6, 9, 0),
      ),
      isFalse,
    );

    final noWindow = Reminder(
      id: 'no-window',
      title: 'Plain',
      description: '',
      type: ReminderType.fixed,
      scheduledAt: DateTime(2026, 12, 6, 10, 0),
    );
    expect(
      ReminderScheduler.shouldNotifyOnUnlock(
        noWindow,
        DateTime(2026, 12, 6, 9, 0),
      ),
      isFalse,
    );

    final inactive = laterTodayInWindow.copyWith(isActive: false);
    expect(
      ReminderScheduler.shouldNotifyOnUnlock(
        inactive,
        DateTime(2026, 12, 6, 9, 0),
      ),
      isFalse,
    );

    final location = Reminder(
      id: 'loc-win',
      title: 'Store',
      description: '',
      type: ReminderType.location,
      scheduledAt: DateTime(2026, 12, 6, 10, 0),
      allowedWindowStart: windowStart,
      allowedWindowEnd: windowEnd,
    );
    expect(
      ReminderScheduler.shouldNotifyOnUnlock(
        location,
        DateTime(2026, 12, 6, 9, 0),
      ),
      isFalse,
    );
  });
}
