import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:finalproject/models/completion_history_entry.dart';
import 'package:finalproject/models/reminder.dart';
import 'package:finalproject/main.dart';
import 'package:finalproject/reminder_pages.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('Dashboard renders starter reminders', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const EasyRemindersApp());
    await tester.pumpAndSettle();

    expect(find.text('EasyReminders'), findsOneWidget);
    expect(find.text('Good morning'), findsOneWidget);
    expect(find.text('Morning walk'), findsOneWidget);
    expect(find.textContaining('Due '), findsWidgets);
  });

  testWidgets('Reminder card has a mark-complete button', (
    WidgetTester tester,
  ) async {
    var completed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReminderCard(
            reminder: Reminder(
              id: 'walk',
              title: 'Morning walk',
              description: 'Take a walk',
              type: ReminderType.fixed,
              scheduledAt: DateTime.now().add(const Duration(hours: 1)),
            ),
            onEdit: () {},
            onDelete: () {},
            onComplete: () => completed = true,
          ),
        ),
      ),
    );

    await tester.tap(find.text('Mark complete'));
    expect(completed, isTrue);
  });

  testWidgets('New reminder sheet opens', (WidgetTester tester) async {
    await tester.pumpWidget(const EasyRemindersApp());

    await tester.tap(find.byIcon(Icons.add_circle_outline));
    await tester.pumpAndSettle();

    expect(find.text('New reminder'), findsWidgets);
    expect(find.text('Save reminder'), findsOneWidget);
  });

  testWidgets('Reminder editor exposes missed-alert retry options', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const EasyRemindersApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.add_circle_outline));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Repeat reminders if missed'));
    await tester.pumpAndSettle();

    expect(find.text('Retry interval'), findsOneWidget);
    expect(find.text('Stop retrying after'), findsOneWidget);
  });

  testWidgets('Reminder editor saves an allowed notification window', (
    WidgetTester tester,
  ) async {
    final savedReminders = <Reminder>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ReminderEditorSheet(onSave: savedReminders.add)),
      ),
    );

    await tester.enterText(find.byType(TextField).first, 'Study');
    await tester.tap(find.text('Limit reminders to a time window'));
    await tester.pumpAndSettle();
    expect(find.textContaining('From '), findsOneWidget);
    expect(find.textContaining('Until '), findsOneWidget);

    await tester.ensureVisible(find.text('Save reminder'));
    await tester.tap(find.text('Save reminder'));
    await tester.pumpAndSettle();

    expect(savedReminders, hasLength(1));
    expect(savedReminders.single.allowedWindowStart?.hour, 7);
    expect(savedReminders.single.allowedWindowStart?.minute, 0);
    expect(savedReminders.single.allowedWindowEnd?.hour, 22);
    expect(savedReminders.single.allowedWindowEnd?.minute, 0);
  });

  testWidgets('Location reminder editor validates and saves geofence data', (
    WidgetTester tester,
  ) async {
    final savedReminders = <Reminder>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ReminderEditorSheet(onSave: savedReminders.add)),
      ),
    );

    await tester.tap(find.text('Fixed'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Location').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(TextField).at(0));
    await tester.enterText(find.byType(TextField).at(0), 'Visit campus');
    await tester.ensureVisible(find.text('Save reminder'));
    await tester.tap(find.text('Save reminder'));
    await tester.pumpAndSettle();

    expect(find.text('Limit reminders to a time window'), findsNothing);
    expect(find.text('Repeat every'), findsNothing);
    expect(find.text('Repeat reminders if missed'), findsNothing);
    expect(
      find.text(
        'Enter valid coordinates and a radius from 100 to 10,000 meters.',
      ),
      findsOneWidget,
    );
    expect(savedReminders, isEmpty);

    await tester.ensureVisible(find.byType(TextField).at(2));
    await tester.enterText(find.byType(TextField).at(2), '34.0522');
    await tester.enterText(find.byType(TextField).at(3), '-118.2437');
    await tester.enterText(find.byType(TextField).at(4), '250');
    await tester.ensureVisible(find.text('Save reminder'));
    await tester.tap(find.text('Save reminder'));
    await tester.pumpAndSettle();

    expect(savedReminders, hasLength(1));
    final saved = savedReminders.single;
    expect(saved.type, ReminderType.location);
    expect(saved.latitude, 34.0522);
    expect(saved.longitude, -118.2437);
    expect(saved.triggerRadiusMeters, 250);
  });

  testWidgets('History page displays synchronized completion entries', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: HistoryPage(
          entries: [
            CompletionHistoryEntry(
              id: 'walk_1',
              reminderId: 'walk',
              reminderTitle: 'Morning walk',
              completedAt: DateTime(2026, 12, 6, 8),
              scheduledAt: DateTime(2026, 12, 6, 7),
            ),
          ],
        ),
      ),
    );

    expect(find.text('Completion history'), findsOneWidget);
    expect(find.text('Morning walk'), findsOneWidget);
  });

  testWidgets('Inactive past-due reminder card shows Completed without button', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReminderCard(
            reminder: Reminder(
              id: 'done',
              title: 'Submit form',
              description: 'Completed one-time task',
              type: ReminderType.fixed,
              scheduledAt: DateTime(2020, 1, 1, 9),
              nextScheduledAt: DateTime(2020, 1, 1, 9),
              isActive: false,
            ),
            onEdit: () {},
            onDelete: () {},
            onComplete: () {},
          ),
        ),
      ),
    );

    expect(find.text('Completed'), findsOneWidget);
    expect(find.text('Mark complete'), findsNothing);
    expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
  });

  testWidgets('Reminder editor adjusts nextScheduledAt to allowed window', (
    WidgetTester tester,
  ) async {
    final savedReminders = <Reminder>[];
    final outOfWindow = DateTime(2026, 12, 15, 23, 30);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReminderEditorSheet(
            reminder: Reminder(
              id: 'late',
              title: 'Late study',
              description: '',
              type: ReminderType.fixed,
              scheduledAt: outOfWindow,
              nextScheduledAt: outOfWindow,
            ),
            onSave: savedReminders.add,
          ),
        ),
      ),
    );

    await tester.tap(find.text('Limit reminders to a time window'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save reminder'));
    await tester.tap(find.text('Save reminder'));
    await tester.pumpAndSettle();

    expect(savedReminders, hasLength(1));
    expect(savedReminders.single.nextScheduledAt, DateTime(2026, 12, 16, 7));
  });
}
