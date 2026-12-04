import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:capstone_jisoo/events/models.dart';
import 'package:capstone_jisoo/maps/models.dart';
import 'package:capstone_jisoo/maps/widgets.dart';

// Create test event data.
Event createTestEvent({
  String eventId = 'test-event-001',
  String title = 'Test Event',
  String type = Event.eventType,
  String location = '1601 Maple St, Carrollton, GA 30118, USA',
}) {
  return Event(
    eventId: eventId,
    title: title,
    type: type,
    location: location,
    timeInfo: DateTime(2026, 12, 15, 14, 30),
    userId: 'test-user',
  );
}

// Create test event map location.
EventMapLocation createTestMapLocation(Event event) {
  return EventMapLocation(
    event: event,
    location: MapLocation(
      latitude: 33.5712523,
      longitude: -85.0968982,
      address: event.location,
    ),
  );
}

// Build a widget test application.
Widget buildTestApp(Widget child) {
  return MaterialApp(
    home: Scaffold(body: Center(child: child)),
  );
}

void main() {
  group('Event marker color tests', () {
    test('1. Event marker is purple', () {
      expect(eventMarkerColor(Event.eventType), Colors.purple);
    });

    test('2. Appointment marker is red', () {
      expect(eventMarkerColor(Event.appointmentType), Colors.red);
    });

    test('3. Unknown marker type is grey', () {
      expect(eventMarkerColor('unknown'), Colors.grey);
    });
  });

  group('Event marker icon tests', () {
    test('4. Event uses calendar icon', () {
      expect(eventMarkerIcon(Event.eventType), Icons.event);
    });

    test('5. Appointment uses people icon', () {
      expect(eventMarkerIcon(Event.appointmentType), Icons.people);
    });

    test('6. Unknown type uses location icon', () {
      expect(eventMarkerIcon('unknown'), Icons.location_on);
    });
  });

  group('Event type label tests', () {
    test('7. Event label is correct', () {
      expect(mapEventTypeLabel(Event.eventType), 'Event');
    });

    test('8. Appointment label is correct', () {
      expect(mapEventTypeLabel(Event.appointmentType), 'Appointment');
    });

    test('9. Deadline label is correct', () {
      expect(mapEventTypeLabel(Event.deadlineType), 'Deadline');
    });
  });

  group('Event marker widget tests', () {
    testWidgets('10. Event marker displays calendar icon', (tester) async {
      final location = createTestMapLocation(createTestEvent());

      await tester.pumpWidget(
        buildTestApp(
          SizedBox(
            width: 56,
            height: 56,
            child: EventMarkerWidget(locations: [location], onTap: () {}),
          ),
        ),
      );

      expect(find.byIcon(Icons.event), findsOneWidget);

      final pin = tester.widget<Icon>(find.byIcon(Icons.location_on));

      expect(pin.color, Colors.purple);
    });

    testWidgets('11. Appointment marker displays people icon', (tester) async {
      final location = createTestMapLocation(
        createTestEvent(type: Event.appointmentType),
      );

      await tester.pumpWidget(
        buildTestApp(
          SizedBox(
            width: 56,
            height: 56,
            child: EventMarkerWidget(locations: [location], onTap: () {}),
          ),
        ),
      );

      expect(find.byIcon(Icons.people), findsOneWidget);

      final pin = tester.widget<Icon>(find.byIcon(Icons.location_on));

      expect(pin.color, Colors.red);
    });

    testWidgets('12. Marker tap triggers callback', (tester) async {
      bool tapped = false;

      await tester.pumpWidget(
        buildTestApp(
          SizedBox(
            width: 56,
            height: 56,
            child: EventMarkerWidget(
              locations: [createTestMapLocation(createTestEvent())],
              onTap: () {
                tapped = true;
              },
            ),
          ),
        ),
      );

      await tester.tap(find.byType(EventMarkerWidget));
      await tester.pump();

      expect(tapped, isTrue);
    });

    testWidgets('13. Multiple events display count', (tester) async {
      final first = createTestMapLocation(
        createTestEvent(eventId: 'event-001'),
      );

      final second = createTestMapLocation(
        createTestEvent(eventId: 'event-002'),
      );

      await tester.pumpWidget(
        buildTestApp(
          SizedBox(
            width: 56,
            height: 56,
            child: EventMarkerWidget(locations: [first, second], onTap: () {}),
          ),
        ),
      );

      expect(find.text('2'), findsOneWidget);
    });

    testWidgets('14. Mixed event marker is orange', (tester) async {
      final first = createTestMapLocation(
        createTestEvent(eventId: 'event-001'),
      );

      final second = createTestMapLocation(
        createTestEvent(eventId: 'event-002', type: Event.appointmentType),
      );

      await tester.pumpWidget(
        buildTestApp(
          SizedBox(
            width: 56,
            height: 56,
            child: EventMarkerWidget(locations: [first, second], onTap: () {}),
          ),
        ),
      );

      expect(find.byIcon(Icons.event_note), findsOneWidget);

      final pin = tester.widget<Icon>(find.byIcon(Icons.location_on));

      expect(pin.color, Colors.deepOrange);
      expect(find.text('2'), findsOneWidget);
    });
  });

  group('Event details widget tests', () {
    testWidgets('15. Event details display correct information', (
      tester,
    ) async {
      final event = createTestEvent(
        title: 'Capstone Test Meeting',
        type: Event.appointmentType,
      );

      await tester.pumpWidget(
        buildTestApp(
          SingleChildScrollView(
            child: EventMapDetailCard(
              eventMapLocation: createTestMapLocation(event),
            ),
          ),
        ),
      );

      expect(find.text('Capstone Test Meeting'), findsOneWidget);

      expect(find.text('Appointment'), findsOneWidget);
      expect(find.text(event.location), findsOneWidget);

      expect(find.text('December 15, 2026'), findsOneWidget);

      expect(find.text('2:30 PM'), findsOneWidget);
    });

    testWidgets('16. Bottom sheet displays event details', (tester) async {
      final location = createTestMapLocation(
        createTestEvent(title: 'Bottom Sheet Test'),
      );

      await tester.pumpWidget(
        buildTestApp(EventMapDetailsSheet(locations: [location])),
      );

      expect(find.text('Event Details'), findsOneWidget);

      expect(find.text('Bottom Sheet Test'), findsOneWidget);

      expect(find.text('Close'), findsOneWidget);
    });

    testWidgets('17. Multiple event details are accessible', (tester) async {
      final first = createTestMapLocation(
        createTestEvent(eventId: 'event-001', title: 'First Event'),
      );

      final second = createTestMapLocation(
        createTestEvent(
          eventId: 'event-002',
          title: 'Second Event',
          type: Event.appointmentType,
        ),
      );

      await tester.pumpWidget(
        buildTestApp(EventMapDetailsSheet(locations: [first, second])),
      );

      expect(find.text('2 Scheduled Items'), findsOneWidget);

      expect(find.text('First Event'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Second Event'),
        100,
        scrollable: find.byType(Scrollable).first,
      );

      expect(find.text('Second Event'), findsOneWidget);
    });

    testWidgets('18. Close button dismisses bottom sheet', (tester) async {
      final location = createTestMapLocation(createTestEvent());

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                return Center(
                  child: ElevatedButton(
                    onPressed: () {
                      showModalBottomSheet<void>(
                        context: context,
                        isScrollControlled: true,
                        builder: (_) {
                          return EventMapDetailsSheet(locations: [location]);
                        },
                      );
                    },
                    child: const Text('Open Details'),
                  ),
                );
              },
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Details'));
      await tester.pumpAndSettle();

      expect(find.text('Event Details'), findsOneWidget);

      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      expect(find.text('Event Details'), findsNothing);
      expect(find.text('Open Details'), findsOneWidget);
    });
  });

  group('Map legend tests', () {
    testWidgets('19. Map legend displays all categories', (tester) async {
      await tester.pumpWidget(buildTestApp(const MapLegend()));

      expect(find.text('Event'), findsOneWidget);
      expect(find.text('Appointment'), findsOneWidget);
      expect(find.text('Mixed events'), findsOneWidget);
      expect(find.text('My Location'), findsOneWidget);
    });

    testWidgets('20. Map legend displays correct icons', (tester) async {
      await tester.pumpWidget(buildTestApp(const MapLegend()));

      expect(find.byIcon(Icons.event), findsOneWidget);
      expect(find.byIcon(Icons.people), findsOneWidget);
      expect(find.byIcon(Icons.event_note), findsOneWidget);
      expect(find.byIcon(Icons.my_location), findsOneWidget);
    });
  });
}
