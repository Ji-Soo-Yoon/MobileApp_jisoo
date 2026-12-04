import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geocoding/geocoding.dart' as geo;

import 'package:capstone_jisoo/events/models.dart';
import 'package:capstone_jisoo/maps/services.dart';

void main() {
  const address = '1601 Maple St, Carrollton, GA 30118, USA';

  geo.Location sampleLocation() {
    return geo.Location(
      latitude: 33.573,
      longitude: -85.099,
      timestamp: DateTime.now(),
    );
  }

  late GeocodingService service;
  late int requestCount;

  setUp(() {
    requestCount = 0;

    service = GeocodingService(
      lookup: (_) async {
        requestCount++;
        return [sampleLocation()];
      },
    );
  });

  test('01. Valid address returns coordinates', () async {
    final result = await service.getLocationFromAddress(address);

    expect(result.latitude, 33.573);
    expect(result.longitude, -85.099);
    expect(result.address, address);
  });

  test('02. Coordinates convert to LatLng', () async {
    final result = await service.getLocationFromAddress(address);

    final point = result.toLatLng();

    expect(point.latitude, 33.573);
    expect(point.longitude, -85.099);
  });

  test('03. Empty address is rejected', () async {
    await expectLater(
      service.getLocationFromAddress(''),
      throwsA(isA<GeocodingServiceException>()),
    );

    expect(requestCount, 0);
  });

  test('04. Whitespace-only address is rejected', () async {
    await expectLater(
      service.getLocationFromAddress('   '),
      throwsA(isA<GeocodingServiceException>()),
    );

    expect(requestCount, 0);
  });

  test('05. No search results are handled', () async {
    final emptyService = GeocodingService(lookup: (_) async => []);

    await expectLater(
      emptyService.getLocationFromAddress(address),
      throwsA(
        isA<GeocodingServiceException>().having(
          (error) => error.message,
          'message',
          'No location found for this address.',
        ),
      ),
    );
  });

  test('06. Platform errors are handled', () async {
    final failingService = GeocodingService(
      lookup: (_) async {
        throw PlatformException(code: 'IO_ERROR');
      },
    );

    await expectLater(
      failingService.getLocationFromAddress(address),
      throwsA(isA<GeocodingServiceException>()),
    );

    expect(failingService.cacheSize, 0);
  });

  test('07. Request timeout is handled', () async {
    final timeoutService = GeocodingService(
      timeout: const Duration(milliseconds: 50),
      lookup: (_) async {
        await Future<void>.delayed(const Duration(milliseconds: 100));

        return [sampleLocation()];
      },
    );

    await expectLater(
      timeoutService.getLocationFromAddress(address),
      throwsA(
        isA<GeocodingServiceException>().having(
          (error) => error.message,
          'message',
          'Geocoding request timed out. Please try again.',
        ),
      ),
    );
  });

  test('08. Successful result is cached', () async {
    await service.getLocationFromAddress(address);

    expect(service.isCached(address), isTrue);
    expect(service.cacheSize, 1);
  });

  test('09. Repeated address uses cache', () async {
    await service.getLocationFromAddress(address);
    await service.getLocationFromAddress(address);

    expect(requestCount, 1);
  });

  test('10. Address normalization works', () async {
    await service.getLocationFromAddress(address);

    await service.getLocationFromAddress('  ${address.toLowerCase()}  ');

    expect(requestCount, 1);
    expect(service.cacheSize, 1);
  });

  test('11. Duplicate concurrent requests are reused', () async {
    await Future.wait([
      service.getLocationFromAddress(address),
      service.getLocationFromAddress(address),
      service.getLocationFromAddress(address),
    ]);

    expect(requestCount, 1);
  });

  test('12. Cache can be cleared', () async {
    await service.getLocationFromAddress(address);

    service.clearCache();

    expect(service.cacheSize, 0);
    expect(service.isCached(address), isFalse);
  });

  test('13. Different addresses use separate cache entries', () async {
    await service.getLocationFromAddress(address);

    await service.getLocationFromAddress('Atlanta, Georgia, USA');

    expect(requestCount, 2);
    expect(service.cacheSize, 2);
  });

  test('14. Event address converts to EventMapLocation', () async {
    final event = Event(
      eventId: 'geocoding-test',
      title: 'Capstone Project Meeting',
      type: Event.appointmentType,
      location: address,
      timeInfo: DateTime.now(),
      userId: 'test-user',
    );

    final result = await service.getEventMapLocation(event);

    expect(result.event, same(event));
    expect(result.location.latitude, 33.573);
    expect(result.location.longitude, -85.099);
    expect(result.location.address, address);
  });

  test('15. Invalid coordinates are rejected', () async {
    final invalidService = GeocodingService(
      lookup: (_) async => [
        geo.Location(latitude: 100, longitude: -85, timestamp: DateTime.now()),
      ],
    );

    await expectLater(
      invalidService.getLocationFromAddress(address),
      throwsA(isA<GeocodingServiceException>()),
    );
  });

  test('16. Failed requests can be retried', () async {
    int attempts = 0;

    final retryService = GeocodingService(
      lookup: (_) async {
        attempts++;

        if (attempts == 1) {
          throw PlatformException(code: 'IO_ERROR');
        }

        return [sampleLocation()];
      },
    );

    await expectLater(
      retryService.getLocationFromAddress(address),
      throwsA(isA<GeocodingServiceException>()),
    );

    final result = await retryService.getLocationFromAddress(address);

    expect(attempts, 2);
    expect(result.latitude, 33.573);
    expect(retryService.cacheSize, 1);
  });

  test('17. Cache size limit is enforced', () async {
    for (int i = 0; i < 101; i++) {
      await service.getLocationFromAddress('Address $i');
    }

    expect(service.cacheSize, 100);
    expect(service.isCached('Address 0'), isFalse);
    expect(service.isCached('Address 100'), isTrue);
  });
}
