import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../events/models.dart';
import '../events/repository.dart';
import 'models.dart';
import 'services.dart';

// =====================================================
// RAF3 Step 7-3: Map Repository
// =====================================================

class MapRepository {
  final LocationService _locationService;
  final GeocodingService _geocodingService;

  bool _disposed = false;

  MapRepository({
    LocationService? locationService,
    GeocodingService? geocodingService,
  }) : _locationService = locationService ?? LocationService(),
       _geocodingService = geocodingService ?? GeocodingService();

  // Verify that the repository is still available.
  void _ensureAvailable() {
    if (_disposed) {
      throw StateError('Map repository has been disposed.');
    }
  }

  // Existing GPS service
  Future<MapLocation> getCurrentLocation() async {
    _ensureAvailable();

    final location = await _locationService.getCurrentLocation();

    _ensureAvailable();

    return location;
  }

  // Filter events for the authenticated user.
  List<Event> filterMapEvents(List<Event> events, String userId) {
    final filteredEvents = events.where((event) {
      return event.userId == userId &&
          (event.type == Event.eventType ||
              event.type == Event.appointmentType);
    }).toList();

    filteredEvents.sort((a, b) => a.eventId.compareTo(b.eventId));

    return filteredEvents;
  }

  // Convert event addresses into map coordinates.
  Future<EventLocationResult> resolveEventLocations(
    List<Event> events,
    String userId, {
    bool Function()? isCancelled,
  }) async {
    _ensureAvailable();

    final mapEvents = filterMapEvents(events, userId);

    final resolvedLocations = <EventMapLocation>[];
    final failedAddresses = <String>{};

    int failedCount = 0;

    bool cancelled() {
      return _disposed || (isCancelled?.call() ?? false);
    }

    for (final event in mapEvents) {
      if (cancelled()) {
        throw StateError('Map request was cancelled.');
      }

      final address = event.location
          .trim()
          .replaceAll(RegExp(r'\s+'), ' ')
          .toLowerCase();

      // Skip empty addresses and repeated failed addresses.
      if (address.isEmpty || failedAddresses.contains(address)) {
        failedCount++;
        continue;
      }

      try {
        final eventMapLocation = await _geocodingService.getEventMapLocation(
          event,
        );

        if (cancelled()) {
          throw StateError('Map request was cancelled.');
        }

        resolvedLocations.add(eventMapLocation);
      } on GeocodingServiceException {
        if (cancelled()) {
          throw StateError('Map request was cancelled.');
        }

        failedAddresses.add(address);
        failedCount++;
      } catch (_) {
        if (cancelled()) {
          throw StateError('Map request was cancelled.');
        }

        failedAddresses.add(address);
        failedCount++;
      }
    }

    if (cancelled()) {
      throw StateError('Map request was cancelled.');
    }

    return EventLocationResult(
      locations: resolvedLocations,
      totalCount: mapEvents.length,
      failedCount: failedCount,
    );
  }

  // Group events at identical coordinates.
  List<List<EventMapLocation>> groupEventLocations(
    List<EventMapLocation> locations,
  ) {
    final groups = <String, List<EventMapLocation>>{};

    for (final item in locations) {
      final latitude = item.location.latitude;
      final longitude = item.location.longitude;

      final key = '$latitude,$longitude';

      groups.putIfAbsent(key, () => <EventMapLocation>[]);

      groups[key]!.add(item);
    }

    return groups.values
        .map((group) => List<EventMapLocation>.unmodifiable(group))
        .toList(growable: false);
  }

  // Existing geocoding cache management
  int get cacheSize => _geocodingService.cacheSize;

  bool isAddressCached(String address) {
    return _geocodingService.isCached(address);
  }

  void clearCache() {
    _geocodingService.clearCache();
  }

  // Dispose the repository and clear temporary data.
  void dispose() {
    _disposed = true;
    clearCache();
  }
}

// =====================================================
// RAF3 Step 7-4: Riverpod Providers
// =====================================================

// Provide a separate repository for each authenticated
// user session and dispose it when no longer needed.
final mapRepositoryProvider = Provider.autoDispose<MapRepository>((ref) {
  ref.watch(eventUserIdProvider);

  final repository = MapRepository();

  ref.onDispose(repository.dispose);

  return repository;
});

// Main map state provider
final mapStateProvider = NotifierProvider.autoDispose<MapNotifier, MapState>(
  MapNotifier.new,
);

// Internal lifecycle token.
// Prevents old asynchronous requests from updating
// a disposed or rebuilt notifier.
class _MapSession {
  bool active = true;
}

// =====================================================
// RAF3 Step 7-4: Map Notifier
// =====================================================

class MapNotifier extends AutoDisposeNotifier<MapState> {
  late MapRepository _repository;
  late _MapSession _session;

  String? _lastEventSignature;

  int _eventRequestGeneration = 0;
  int _gpsRequestGeneration = 0;

  @override
  MapState build() {
    final userId = ref.watch(eventUserIdProvider);

    _repository = ref.watch(mapRepositoryProvider);

    final session = _MapSession();
    _session = session;

    _lastEventSignature = null;

    _eventRequestGeneration++;
    _gpsRequestGeneration++;

    // Invalidate unfinished requests on disposal
    // or authentication changes.
    ref.onDispose(() {
      session.active = false;
    });

    if (userId != null) {
      // Listen to RAF2 event changes, including
      // automatic synchronization and CRUD operations.
      ref.listen<AsyncValue<List<Event>>>(eventListProvider, (previous, next) {
        if (!_isSessionActive(session, userId)) {
          return;
        }

        _handleEventState(next, userId, session);
      });

      // Read the initial event list after state creation.
      scheduleMicrotask(() {
        if (!_isSessionActive(session, userId)) {
          return;
        }

        _handleEventState(ref.read(eventListProvider), userId, session);
      });
    }

    // A new state is created whenever the user changes.
    return MapState(userId: userId, isLoadingEvents: userId != null);
  }

  // ===================================================
  // RAF3 Step 7-6: Authentication and request safety
  // ===================================================

  bool _isSessionActive(_MapSession session, String userId) {
    return session.active &&
        identical(_session, session) &&
        FirebaseAuth.instance.currentUser?.uid == userId;
  }

  bool _isCurrentEventRequest(
    _MapSession session,
    String userId,
    int generation,
  ) {
    return _isSessionActive(session, userId) &&
        generation == _eventRequestGeneration;
  }

  bool _isCurrentGpsRequest(
    _MapSession session,
    String userId,
    int generation,
  ) {
    return _isSessionActive(session, userId) &&
        generation == _gpsRequestGeneration;
  }

  // Detect actual event changes.
  String _createEventSignature(List<Event> events) {
    return jsonEncode(events.map((event) => event.toMap()).toList());
  }

  // ===================================================
  // Event state management
  // ===================================================

  void _handleEventState(
    AsyncValue<List<Event>> eventState,
    String userId,
    _MapSession session,
  ) {
    if (!_isSessionActive(session, userId)) {
      return;
    }

    // The explicit refresh operation handles its own
    // loading state and final event data.
    if (state.isRefreshingEvents) {
      return;
    }

    if (eventState.isLoading) {
      state = state.copyWith(isLoadingEvents: true);

      return;
    }

    if (eventState.hasError) {
      _eventRequestGeneration++;
      _lastEventSignature = null;

      state = state.copyWith(
        isLoadingEvents: false,
        eventError: 'Unable to load events. Please try again.',
      );

      return;
    }

    final events = eventState.valueOrNull;

    if (events == null) {
      state = state.copyWith(
        isLoadingEvents: false,
        eventError: 'Event data is not available.',
      );

      return;
    }

    unawaited(_loadEventLocations(events, userId, session));
  }

  // Convert event addresses and update map state.
  Future<void> _loadEventLocations(
    List<Event> events,
    String userId,
    _MapSession session, {
    bool force = false,
  }) async {
    if (!_isSessionActive(session, userId)) {
      return;
    }

    final repository = _repository;

    final mapEvents = repository.filterMapEvents(events, userId);

    final signature = _createEventSignature(mapEvents);

    // Avoid unnecessary repeated geocoding.
    if (!force && _lastEventSignature == signature) {
      return;
    }

    final generation = ++_eventRequestGeneration;

    state = state.copyWith(
      isLoadingEvents: mapEvents.isNotEmpty,
      eventLocations: const [],
      totalMapEvents: mapEvents.length,
      failedEventCount: 0,
      clearEventError: true,
    );

    try {
      final result = await repository.resolveEventLocations(
        mapEvents,
        userId,
        isCancelled: () {
          return !_isCurrentEventRequest(session, userId, generation);
        },
      );

      if (!_isCurrentEventRequest(session, userId, generation)) {
        return;
      }

      _lastEventSignature = signature;

      state = state.copyWith(
        eventLocations: result.locations,
        totalMapEvents: result.totalCount,
        failedEventCount: result.failedCount,
        isLoadingEvents: false,
        clearEventError: true,
      );
    } catch (_) {
      if (!_isCurrentEventRequest(session, userId, generation)) {
        return;
      }

      _lastEventSignature = null;

      state = state.copyWith(
        isLoadingEvents: false,
        eventError:
            'Unable to load event locations. '
            'Please try again.',
      );
    }
  }

  // ===================================================
  // Refresh event locations
  // ===================================================

  Future<String?> refreshEvents() async {
    final userId = state.userId;
    final session = _session;

    if (userId == null || !_isSessionActive(session, userId)) {
      return 'Please sign in to view your events.';
    }

    if (state.isRefreshingEvents) {
      return null;
    }

    // Invalidate unfinished automatic event requests.
    _eventRequestGeneration++;
    _lastEventSignature = null;

    state = state.copyWith(
      isRefreshingEvents: true,
      isLoadingEvents: false,
      clearEventError: true,
    );

    try {
      // Reuse the existing RAF2 event refresh operation.
      await ref.read(eventListProvider.notifier).refreshEvents();

      if (!_isSessionActive(session, userId)) {
        return null;
      }

      final eventState = ref.read(eventListProvider);

      if (eventState.hasError) {
        throw StateError('Unable to refresh events.');
      }

      final events = eventState.valueOrNull;

      if (events == null) {
        throw StateError('Event data is not available.');
      }

      await _loadEventLocations(events, userId, session, force: true);

      if (!_isSessionActive(session, userId)) {
        return null;
      }

      if (state.hasEventError) {
        return state.eventError;
      }

      return state.failedEventCount == 0
          ? 'Event locations refreshed.'
          : 'Event locations refreshed. '
                '${state.failedEventCount} '
                'location(s) unavailable.';
    } catch (_) {
      if (!_isSessionActive(session, userId)) {
        return null;
      }

      const message = 'Unable to refresh events. Please try again.';

      state = state.copyWith(isLoadingEvents: false, eventError: message);

      return message;
    } finally {
      if (_isSessionActive(session, userId)) {
        state = state.copyWith(isRefreshingEvents: false);

        // Check for event changes that occurred during
        // the explicit refresh operation.
        final latest = ref.read(eventListProvider);

        if (!latest.isLoading &&
            !latest.hasError &&
            latest.valueOrNull != null &&
            !state.hasEventError) {
          final latestEvents = _repository.filterMapEvents(
            latest.valueOrNull!,
            userId,
          );

          final latestSignature = _createEventSignature(latestEvents);

          if (latestSignature != _lastEventSignature) {
            _handleEventState(latest, userId, session);
          }
        }
      }
    }
  }

  // ===================================================
  // GPS current location state management
  // ===================================================

  Future<MapLocation?> getCurrentLocation() async {
    final userId = state.userId;
    final session = _session;

    if (userId == null || !_isSessionActive(session, userId)) {
      return null;
    }

    if (state.isLocating) {
      return null;
    }

    final generation = ++_gpsRequestGeneration;
    final repository = _repository;

    state = state.copyWith(isLocating: true, clearLocationError: true);

    try {
      final location = await repository.getCurrentLocation();

      if (!_isCurrentGpsRequest(session, userId, generation)) {
        return null;
      }

      state = state.copyWith(
        currentLocation: location,
        clearLocationError: true,
      );

      return location;
    } on LocationServiceException catch (error) {
      if (_isCurrentGpsRequest(session, userId, generation)) {
        state = state.copyWith(locationError: error.message);
      }

      return null;
    } catch (error) {
      if (_isCurrentGpsRequest(session, userId, generation)) {
        state = state.copyWith(
          locationError:
              'Unable to obtain the current location: '
              '$error',
        );
      }

      return null;
    } finally {
      if (_isCurrentGpsRequest(session, userId, generation)) {
        state = state.copyWith(isLocating: false);
      }
    }
  }
}

// =====================================================
// RAF3 Step 7: Derived map providers
// =====================================================

// Only expose event locations owned by the current user.
final visibleEventLocationsProvider =
    Provider.autoDispose<List<EventMapLocation>>((ref) {
      final mapState = ref.watch(mapStateProvider);
      final userId = ref.watch(eventUserIdProvider);

      if (userId == null ||
          mapState.userId != userId ||
          FirebaseAuth.instance.currentUser?.uid != userId) {
        return const [];
      }

      return List.unmodifiable(
        mapState.eventLocations.where((item) => item.event.userId == userId),
      );
    });

// Group visible events at identical coordinates.
final groupedEventLocationsProvider =
    Provider.autoDispose<List<List<EventMapLocation>>>((ref) {
      final repository = ref.watch(mapRepositoryProvider);

      final locations = ref.watch(visibleEventLocationsProvider);

      return repository.groupEventLocations(locations);
    });
