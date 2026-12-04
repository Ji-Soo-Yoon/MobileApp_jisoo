import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:capstone_jisoo/events/models.dart';
import 'package:capstone_jisoo/maps/services.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  final service = GeocodingService();

  const uwgAddress = '1601 Maple St, Carrollton, GA 30118, USA';

  testWidgets('01. Real UWG address geocoding', (tester) async {
    final location = await service.getLocationFromAddress(uwgAddress);

    expect(location.latitude, closeTo(33.573, 0.03));
    expect(location.longitude, closeTo(-85.099, 0.03));

    // ignore: avoid_print
    print('UWG: ${location.latitude}, ${location.longitude}');
  });

  testWidgets('02. Real Atlanta address geocoding', (tester) async {
    final location = await service.getLocationFromAddress(
      'Atlanta, Georgia, USA',
    );

    expect(location.latitude, closeTo(33.749, 0.1));
    expect(location.longitude, closeTo(-84.388, 0.1));

    // ignore: avoid_print
    print('Atlanta: ${location.latitude}, ${location.longitude}');
  });

  testWidgets('03. Real Event address conversion', (tester) async {
    final event = Event(
      eventId: 'integration-test-event',
      title: 'Capstone Project Meeting',
      type: Event.appointmentType,
      location: uwgAddress,
      timeInfo: DateTime.now(),
      userId: 'integration-test-user',
    );

    final result = await service.getEventMapLocation(event);

    expect(result.event, same(event));
    expect(result.location.latitude, closeTo(33.573, 0.03));
    expect(result.location.longitude, closeTo(-85.099, 0.03));

    // ignore: avoid_print
    print('Event address conversion successful.');
  });

  testWidgets('04. Real address result is cached', (tester) async {
    final first = await service.getLocationFromAddress(uwgAddress);

    final second = await service.getLocationFromAddress(uwgAddress);

    expect(identical(first, second), isTrue);
    expect(service.isCached(uwgAddress), isTrue);

    // ignore: avoid_print
    print('Cache verification successful.');
  });

  testWidgets('05. Empty address validation', (tester) async {
    await expectLater(
      service.getLocationFromAddress(''),
      throwsA(isA<GeocodingServiceException>()),
    );
  });
}
