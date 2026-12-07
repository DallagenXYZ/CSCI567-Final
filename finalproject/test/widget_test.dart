import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:finalproject/main.dart';

void main() {
  testWidgets('Dashboard renders starter reminders', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const EasyRemindersApp());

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
}
