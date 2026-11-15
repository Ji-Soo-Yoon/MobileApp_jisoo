import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tests_jisoo/widgets/greeting_card.dart';

void main() {
  testWidgets('Render check', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: GreetingCard(userName: 'Alice')),
      ),
    );

    expect(find.text('Hello, Alice!'), findsOneWidget);
  });

  testWidgets('Initial state check', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: GreetingCard(userName: 'Alice')),
      ),
    );

    expect(find.text('Likes: 0'), findsOneWidget);
  });

  testWidgets('Interaction check', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: GreetingCard(userName: 'Alice')),
      ),
    );

    await tester.tap(find.byKey(const Key('like_button_key')));

    await tester.pump();

    expect(find.text('Likes: 1'), findsOneWidget);
  });
}
