import 'package:latlong2/latlong.dart';

import '../events/models.dart';

// RAF3 Step 2: Map location model
class MapLocation {
  final double latitude;
  final double longitude;
  final String? address;

  MapLocation({required this.latitude, required this.longitude, this.address}) {
    // Validate latitude
    if (!latitude.isFinite || latitude < -90 || latitude > 90) {
      throw ArgumentError('Latitude must be between -90 and 90.');
    }

    // Validate longitude
    if (!longitude.isFinite || longitude < -180 || longitude > 180) {
      throw ArgumentError('Longitude must be between -180 and 180.');
    }
  }

  // Convert coordinates to LatLng
  LatLng toLatLng() {
    return LatLng(latitude, longitude);
  }
}

// Event map location model
class EventMapLocation {
  final Event event;
  final MapLocation location;

  const EventMapLocation({required this.event, required this.location});
}

// RAF3 Step 7: Event geocoding result model
class EventLocationResult {
  final List<EventMapLocation> locations;
  final int totalCount;
  final int failedCount;

  EventLocationResult({
    required List<EventMapLocation> locations,
    required this.totalCount,
    required this.failedCount,
  }) : locations = List.unmodifiable(locations);

  int get successCount => locations.length;

  bool get hasFailures => failedCount > 0;

  bool get isEmpty => locations.isEmpty;
}

// RAF3 Step 7: Immutable map state model
class MapState {
  final String? userId;
  final MapLocation? currentLocation;

  final List<EventMapLocation> eventLocations;

  final bool isLocating;
  final bool isLoadingEvents;
  final bool isRefreshingEvents;

  final int failedEventCount;
  final int totalMapEvents;

  final String? eventError;
  final String? locationError;

  MapState({
    this.userId,
    this.currentLocation,
    List<EventMapLocation> eventLocations = const [],
    this.isLocating = false,
    this.isLoadingEvents = false,
    this.isRefreshingEvents = false,
    this.failedEventCount = 0,
    this.totalMapEvents = 0,
    this.eventError,
    this.locationError,
  }) : eventLocations = List.unmodifiable(eventLocations);

  // Combined event loading status
  bool get isBusy => isLoadingEvents || isRefreshingEvents;

  bool get hasEventLocations => eventLocations.isNotEmpty;

  bool get hasEventError => eventError != null;

  bool get hasLocationError => locationError != null;

  int get visibleEventCount => eventLocations.length;

  // Create an updated immutable state.
  MapState copyWith({
    MapLocation? currentLocation,
    bool clearCurrentLocation = false,
    List<EventMapLocation>? eventLocations,
    bool? isLocating,
    bool? isLoadingEvents,
    bool? isRefreshingEvents,
    int? failedEventCount,
    int? totalMapEvents,
    String? eventError,
    bool clearEventError = false,
    String? locationError,
    bool clearLocationError = false,
  }) {
    return MapState(
      userId: userId,
      currentLocation: clearCurrentLocation
          ? null
          : currentLocation ?? this.currentLocation,
      eventLocations: eventLocations ?? this.eventLocations,
      isLocating: isLocating ?? this.isLocating,
      isLoadingEvents: isLoadingEvents ?? this.isLoadingEvents,
      isRefreshingEvents: isRefreshingEvents ?? this.isRefreshingEvents,
      failedEventCount: failedEventCount ?? this.failedEventCount,
      totalMapEvents: totalMapEvents ?? this.totalMapEvents,
      eventError: clearEventError ? null : eventError ?? this.eventError,
      locationError: clearLocationError
          ? null
          : locationError ?? this.locationError,
    );
  }
}
