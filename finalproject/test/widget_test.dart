import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:finalproject/main.dart';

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
    await tester.tap(find.text('Repeat alerts if missed'));
    await tester.pumpAndSettle();

    expect(find.text('Retry interval'), findsOneWidget);
    expect(find.text('Stop retrying after'), findsOneWidget);
  });
}
