import 'dart:async';

import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart' as geo;

import '../core/config.dart';
import '../events/models.dart';
import 'models.dart';

// RAF3 Step 4: GPS location exception
class LocationServiceException implements Exception {
  final String message;

  const LocationServiceException(this.message);

  @override
  String toString() => message;
}

// RAF3 Step 4: GPS location service
class LocationService {
  Future<bool> isLocationServiceEnabled() {
    return Geolocator.isLocationServiceEnabled();
  }

  Future<LocationPermission> checkPermission() {
    return Geolocator.checkPermission();
  }

  Future<LocationPermission> requestPermission() {
    return Geolocator.requestPermission();
  }

  Future<void> _ensureLocationPermission() async {
    final serviceEnabled = await isLocationServiceEnabled();

    if (!serviceEnabled) {
      throw const LocationServiceException(
        'Location services are disabled. Please enable GPS.',
      );
    }

    LocationPermission permission = await checkPermission();

    if (permission == LocationPermission.denied) {
      permission = await requestPermission();
    }

    if (permission == LocationPermission.denied) {
      throw const LocationServiceException('Location permission was denied.');
    }

    if (permission == LocationPermission.deniedForever) {
      throw const LocationServiceException(
        'Location permission is permanently denied. '
        'Please enable it in the app settings.',
      );
    }

    if (permission != LocationPermission.whileInUse &&
        permission != LocationPermission.always) {
      throw const LocationServiceException(
        'Location permission is unavailable.',
      );
    }
  }

  Future<Position> getCurrentPosition() async {
    await _ensureLocationPermission();

    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 30),
        ),
      );
    } on TimeoutException {
      throw const LocationServiceException(
        'Unable to obtain the current location. '
        'Please try again.',
      );
    } on LocationServiceDisabledException {
      throw const LocationServiceException(
        'Location services are disabled. Please enable GPS.',
      );
    } on PermissionDeniedException {
      throw const LocationServiceException('Location permission was denied.');
    }
  }

  Future<MapLocation> getCurrentLocation() async {
    final position = await getCurrentPosition();

    return MapLocation(
      latitude: position.latitude,
      longitude: position.longitude,
    );
  }

  Future<bool> openLocationSettings() {
    return Geolocator.openLocationSettings();
  }

  Future<bool> openAppSettings() {
    return Geolocator.openAppSettings();
  }
}

// RAF3 Step 5: Geocoding exception
class GeocodingServiceException implements Exception {
  final String message;

  const GeocodingServiceException(this.message);

  @override
  String toString() => message;
}

// RAF3 Step 5: Geocoding service
class GeocodingService {
  final Future<List<geo.Location>> Function(String) _lookup;
  final Duration timeout;

  // Store successful address conversions
  final Map<String, MapLocation> _cache = {};

  // Prevent duplicate requests for the same address
  final Map<String, Future<MapLocation>> _pendingRequests = {};

  GeocodingService({
    Future<List<geo.Location>> Function(String)? lookup,
    this.timeout = MapConfig.geocodingTimeout,
  }) : _lookup = lookup ?? geo.locationFromAddress;

  // Normalize address input
  String _normalizeAddress(String address) {
    return address.trim().replaceAll(RegExp(r'\s+'), ' ');
  }

  // Number of cached addresses
  int get cacheSize => _cache.length;

  // Check whether an address is cached
  bool isCached(String address) {
    final key = _normalizeAddress(address).toLowerCase();
    return _cache.containsKey(key);
  }

  // Clear cached address results
  void clearCache() {
    _cache.clear();
  }

  // Convert an address into a MapLocation
  Future<MapLocation> getLocationFromAddress(String address) async {
    final normalizedAddress = _normalizeAddress(address);

    if (normalizedAddress.isEmpty) {
      throw const GeocodingServiceException('Address cannot be empty.');
    }

    final key = normalizedAddress.toLowerCase();

    // Return cached result when available
    final cachedLocation = _cache[key];

    if (cachedLocation != null) {
      return cachedLocation;
    }

    // Reuse an existing request for the same address
    final pendingRequest = _pendingRequests[key];

    if (pendingRequest != null) {
      return pendingRequest;
    }

    final request = _resolveAddress(normalizedAddress, key);

    _pendingRequests[key] = request;

    try {
      return await request;
    } finally {
      _pendingRequests.remove(key);
    }
  }

  // Perform the actual geocoding request
  Future<MapLocation> _resolveAddress(String address, String key) async {
    try {
      final locations = await _lookup(address).timeout(timeout);

      if (locations.isEmpty) {
        throw const GeocodingServiceException(
          'No location found for this address.',
        );
      }

      final result = locations.first;

      final mapLocation = MapLocation(
        latitude: result.latitude,
        longitude: result.longitude,
        address: address,
      );

      // Limit the cache size
      if (_cache.length >= MapConfig.geocodingCacheLimit) {
        _cache.remove(_cache.keys.first);
      }

      _cache[key] = mapLocation;

      return mapLocation;
    } on TimeoutException {
      throw const GeocodingServiceException(
        'Geocoding request timed out. Please try again.',
      );
    } on geo.NoResultFoundException {
      throw const GeocodingServiceException(
        'No location found for this address.',
      );
    } on PlatformException {
      throw const GeocodingServiceException(
        'Geocoding service is unavailable. '
        'Check your connection and try again.',
      );
    } on GeocodingServiceException {
      rethrow;
    } on ArgumentError {
      throw const GeocodingServiceException(
        'Invalid coordinates returned by the geocoding service.',
      );
    } catch (_) {
      throw const GeocodingServiceException(
        'Unable to convert the address into coordinates.',
      );
    }
  }

  // Convert an Event address into an EventMapLocation
  Future<EventMapLocation> getEventMapLocation(Event event) async {
    final location = await getLocationFromAddress(event.location);

    return EventMapLocation(event: event, location: location);
  }
}
