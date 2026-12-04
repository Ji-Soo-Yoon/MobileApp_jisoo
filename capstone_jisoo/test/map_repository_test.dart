import 'package:flutter_test/flutter_test.dart';

import 'package:capstone_jisoo/events/models.dart';
import 'package:capstone_jisoo/maps/models.dart';
import 'package:capstone_jisoo/maps/repository.dart';
import 'package:capstone_jisoo/maps/services.dart';

// Test event factory
Event createEvent({
  String id = 'event-1',
  String title = 'Map Repository Test',
  String type = Event.eventType,
  String userId = 'user-a',
  String address = 'UWG',
}) {
  return Event(
    eventId: id,
    title: title,
    type: type,
    location: address,
    timeInfo: DateTime(2026, 12, 15, 14),
    userId: userId,
  );
}

// Fake GPS service
class FakeLocationService extends LocationService {
  bool shouldFail = false;

  @override
  Future<MapLocation> getCurrentLocation() async {
    if (shouldFail) {
      throw LocationServiceException('GPS is unavailable.');
    }

    return MapLocation(latitude: 33.5712, longitude: -85.0968);
  }
}

// Fake geocoding service
class FakeGeocodingService extends GeocodingService {
  final Map<String, MapLocation> _testCache = {};

  int lookupCount = 0;

  String normalize(String address) {
    return address.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
  }

  @override
  Future<MapLocation> getLocationFromAddress(String address) async {
    final key = normalize(address);

    if (_testCache.containsKey(key)) {
      return _testCache[key]!;
    }

    lookupCount++;

    if (key.isEmpty || key == 'invalid') {
      throw GeocodingServiceException('No location found for this address.');
    }

    final location = key == 'atlanta'
        ? MapLocation(latitude: 33.749, longitude: -84.388, address: address)
        : MapLocation(latitude: 33.5712, longitude: -85.0968, address: address);

    _testCache[key] = location;

    return location;
  }

  @override
  Future<EventMapLocation> getEventMapLocation(Event event) async {
    final location = await getLocationFromAddress(event.location);

    return EventMapLocation(event: event, location: location);
  }

  @override
  int get cacheSize => _testCache.length;

  @override
  bool isCached(String address) {
    return _testCache.containsKey(normalize(address));
  }

  @override
  void clearCache() {
    _testCache.clear();
  }
}

void main() {
  late FakeLocationService gps;
  late FakeGeocodingService geocoding;
  late MapRepository repository;

  setUp(() {
    gps = FakeLocationService();
    geocoding = FakeGeocodingService();

    repository = MapRepository(
      locationService: gps,
      geocodingService: geocoding,
    );
  });

  tearDown(() {
    repository.dispose();
  });

  // ===================================================
  // Group 1: Map models (5 tests)
  // ===================================================

  group('Map models', () {
    test('1. MapLocation converts to LatLng', () {
      final location = MapLocation(latitude: 33.5712, longitude: -85.0968);

      expect(location.toLatLng().latitude, 33.5712);
      expect(location.toLatLng().longitude, -85.0968);
    });

    test('2. Invalid latitude is rejected', () {
      expect(
        () => MapLocation(latitude: 100, longitude: 0),
        throwsArgumentError,
      );
    });

    test('3. Invalid longitude is rejected', () {
      expect(
        () => MapLocation(latitude: 0, longitude: 200),
        throwsArgumentError,
      );
    });

    test('4. EventLocationResult calculates counts', () {
      final result = EventLocationResult(
        locations: [
          EventMapLocation(
            event: createEvent(),
            location: MapLocation(latitude: 33, longitude: -85),
          ),
        ],
        totalCount: 2,
        failedCount: 1,
      );

      expect(result.successCount, 1);
      expect(result.failedCount, 1);
      expect(result.hasFailures, isTrue);
      expect(result.isEmpty, isFalse);
    });

    test('5. Result locations are immutable', () {
      final result = EventLocationResult(
        locations: [],
        totalCount: 0,
        failedCount: 0,
      );

      expect(
        () => result.locations.add(
          EventMapLocation(
            event: createEvent(),
            location: MapLocation(latitude: 33, longitude: -85),
          ),
        ),
        throwsUnsupportedError,
      );
    });
  });

  // ===================================================
  // Group 2: MapState (5 tests)
  // ===================================================

  group('MapState', () {
    test('6. Initial state has correct defaults', () {
      final state = MapState(userId: 'user-a');

      expect(state.userId, 'user-a');
      expect(state.currentLocation, isNull);
      expect(state.eventLocations, isEmpty);
      expect(state.isBusy, isFalse);
      expect(state.isLocating, isFalse);
      expect(state.failedEventCount, 0);
    });

    test('7. copyWith updates state immutably', () {
      final original = MapState(userId: 'user-a');

      final updated = original.copyWith(
        isLoadingEvents: true,
        totalMapEvents: 3,
      );

      expect(original.isLoadingEvents, isFalse);
      expect(original.totalMapEvents, 0);

      expect(updated.isLoadingEvents, isTrue);
      expect(updated.totalMapEvents, 3);
      expect(updated.userId, 'user-a');
      expect(updated.isBusy, isTrue);
    });

    test('8. Event and GPS errors can be cleared', () {
      final state = MapState(
        eventError: 'Event error',
        locationError: 'GPS error',
      );

      final updated = state.copyWith(
        clearEventError: true,
        clearLocationError: true,
      );

      expect(updated.eventError, isNull);
      expect(updated.locationError, isNull);
      expect(updated.hasEventError, isFalse);
      expect(updated.hasLocationError, isFalse);
    });

    test('9. GPS location can be cleared', () {
      final state = MapState(
        currentLocation: MapLocation(latitude: 33, longitude: -85),
      );

      final updated = state.copyWith(clearCurrentLocation: true);

      expect(state.currentLocation, isNotNull);
      expect(updated.currentLocation, isNull);
    });

    test('10. State event list is immutable', () {
      final state = MapState();

      expect(
        () => state.eventLocations.add(
          EventMapLocation(
            event: createEvent(),
            location: MapLocation(latitude: 33, longitude: -85),
          ),
        ),
        throwsUnsupportedError,
      );
    });
  });

  // ===================================================
  // Group 3: Event filtering (4 tests)
  // ===================================================

  group('Event filtering', () {
    test('11. Event and Appointment are included', () {
      final events = [
        createEvent(id: '1'),
        createEvent(id: '2', type: Event.appointmentType),
      ];

      final result = repository.filterMapEvents(events, 'user-a');

      expect(result.length, 2);
    });

    test('12. Deadline is excluded', () {
      final events = [createEvent(type: Event.deadlineType)];

      expect(repository.filterMapEvents(events, 'user-a'), isEmpty);
    });

    test('13. Other user events are excluded', () {
      final events = [
        createEvent(id: '1', userId: 'user-a'),
        createEvent(id: '2', userId: 'user-b'),
      ];

      final result = repository.filterMapEvents(events, 'user-a');

      expect(result.length, 1);
      expect(result.first.userId, 'user-a');
    });

    test('14. Events are sorted by event ID', () {
      final events = [
        createEvent(id: 'c'),
        createEvent(id: 'a'),
        createEvent(id: 'b'),
      ];

      final result = repository.filterMapEvents(events, 'user-a');

      expect(result.map((event) => event.eventId).toList(), ['a', 'b', 'c']);
    });
  });

  // ===================================================
  // Group 4: Geocoding and grouping (7 tests)
  // ===================================================

  group('Geocoding and grouping', () {
    test('15. Valid address resolves successfully', () async {
      final result = await repository.resolveEventLocations([
        createEvent(),
      ], 'user-a');

      expect(result.totalCount, 1);
      expect(result.successCount, 1);
      expect(result.failedCount, 0);
    });

    test('16. Invalid address does not stop others', () async {
      final result = await repository.resolveEventLocations([
        createEvent(id: '1', address: 'invalid'),
        createEvent(id: '2', address: 'UWG'),
      ], 'user-a');

      expect(result.totalCount, 2);
      expect(result.successCount, 1);
      expect(result.failedCount, 1);
    });

    test('17. Empty address is skipped', () async {
      final result = await repository.resolveEventLocations([
        createEvent(address: '   '),
      ], 'user-a');

      expect(result.failedCount, 1);
      expect(result.successCount, 0);
      expect(geocoding.lookupCount, 0);
    });

    test('18. Repeated failed address is skipped', () async {
      final result = await repository.resolveEventLocations([
        createEvent(id: '1', address: 'invalid'),
        createEvent(id: '2', address: ' INVALID '),
      ], 'user-a');

      expect(result.failedCount, 2);
      expect(geocoding.lookupCount, 1);
    });

    test('19. Same address reuses service cache', () async {
      final result = await repository.resolveEventLocations([
        createEvent(id: '1', address: 'UWG'),
        createEvent(id: '2', address: ' uwg '),
      ], 'user-a');

      expect(result.successCount, 2);
      expect(geocoding.lookupCount, 1);
      expect(repository.cacheSize, 1);
      expect(repository.isAddressCached('UWG'), isTrue);
    });

    test('20. Identical coordinates are grouped', () async {
      final result = await repository.resolveEventLocations([
        createEvent(id: '1'),
        createEvent(id: '2', type: Event.appointmentType),
      ], 'user-a');

      final groups = repository.groupEventLocations(result.locations);

      expect(groups.length, 1);
      expect(groups.first.length, 2);
    });

    test('21. Different coordinates remain separate', () async {
      final result = await repository.resolveEventLocations([
        createEvent(id: '1', address: 'UWG'),
        createEvent(id: '2', address: 'Atlanta'),
      ], 'user-a');

      final groups = repository.groupEventLocations(result.locations);

      expect(groups.length, 2);
    });
  });

  // ===================================================
  // Group 5: GPS and lifecycle (4 tests)
  // ===================================================

  group('GPS and lifecycle', () {
    test('22. GPS location is returned', () async {
      final location = await repository.getCurrentLocation();

      expect(location.latitude, 33.5712);
      expect(location.longitude, -85.0968);
    });

    test('23. GPS exception is propagated', () async {
      gps.shouldFail = true;

      await expectLater(
        repository.getCurrentLocation(),
        throwsA(isA<LocationServiceException>()),
      );
    });

    test('24. Cancelled event request is rejected', () async {
      await expectLater(
        repository.resolveEventLocations(
          [createEvent()],
          'user-a',
          isCancelled: () => true,
        ),
        throwsStateError,
      );

      expect(geocoding.lookupCount, 0);
    });

    test('25. Disposal clears cache and blocks GPS', () async {
      await repository.resolveEventLocations([createEvent()], 'user-a');

      expect(repository.cacheSize, 1);

      repository.dispose();

      expect(repository.cacheSize, 0);

      await expectLater(repository.getCurrentLocation(), throwsStateError);
    });
  });
}
