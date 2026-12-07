import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:finalproject/models/reminder.dart';
import 'package:finalproject/services/reminder_repository.dart';
import 'package:finalproject/services/reminder_scheduler.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('scheduler uses completion-relative recurrence', () {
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

    expect(
      completed.nextScheduledAt,
      completedAt.add(const Duration(hours: 2)),
    );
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
  });
}
