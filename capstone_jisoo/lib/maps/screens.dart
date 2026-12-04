import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../core/config.dart';
import '../core/widgets.dart' show AppScaffold;
import '../events/repository.dart';
import 'models.dart';
import 'repository.dart';
import 'widgets.dart';

// =====================================================
// RAF3 Step 7-5: Refactored Map Screen
// =====================================================

class MapScreen extends ConsumerStatefulWidget {
  const MapScreen({super.key});

  @override
  ConsumerState<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends ConsumerState<MapScreen> {
  final MapController _mapController = MapController();

  bool _mapReady = false;

  // ===================================================
  // Display messages
  // ===================================================

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 4)),
      );
  }

  // ===================================================
  // Refresh event locations through MapNotifier
  // ===================================================

  Future<void> _refreshEvents() async {
    final userId = ref.read(eventUserIdProvider);

    if (userId == null) {
      _showMessage('Please sign in to view your events.');
      return;
    }

    final message = await ref.read(mapStateProvider.notifier).refreshEvents();

    if (!mounted ||
        ref.read(eventUserIdProvider) != userId ||
        FirebaseAuth.instance.currentUser?.uid != userId) {
      return;
    }

    if (message != null) {
      _showMessage(message);
    }
  }

  // ===================================================
  // GPS current location through MapNotifier
  // ===================================================

  Future<void> _getCurrentLocation() async {
    if (!_mapReady) return;

    final userId = ref.read(eventUserIdProvider);
    final mapState = ref.read(mapStateProvider);

    if (userId == null || mapState.isLocating) {
      return;
    }

    final location = await ref
        .read(mapStateProvider.notifier)
        .getCurrentLocation();

    if (!mounted ||
        ref.read(eventUserIdProvider) != userId ||
        FirebaseAuth.instance.currentUser?.uid != userId) {
      return;
    }

    if (location != null) {
      if (_mapReady) {
        _mapController.move(location.toLatLng(), 17.0);
      }

      _showMessage(
        'Current location found.\n'
        'Latitude: '
        '${location.latitude.toStringAsFixed(6)}\n'
        'Longitude: '
        '${location.longitude.toStringAsFixed(6)}',
      );
    } else {
      final error = ref.read(mapStateProvider).locationError;

      if (error != null) {
        _showMessage(error);
      }
    }
  }

  // ===================================================
  // Existing map zoom functionality
  // ===================================================

  void _changeZoom(double amount) {
    if (!_mapReady) return;

    final camera = _mapController.camera;

    final zoom = (camera.zoom + amount)
        .clamp(MapConfig.minZoom, MapConfig.maxZoom)
        .toDouble();

    _mapController.move(camera.center, zoom);
  }

  // ===================================================
  // Fit all visible event locations
  // ===================================================

  void _fitEventLocations() {
    if (!_mapReady) return;

    final locations = ref.read(visibleEventLocationsProvider);

    final points = locations
        .map((item) => item.location.toLatLng())
        .toSet()
        .toList();

    if (points.isEmpty) {
      _showMessage('No event locations available.');
      return;
    }

    if (points.length == 1) {
      _mapController.move(points.first, 16.0);
      return;
    }

    _mapController.fitCamera(
      CameraFit.coordinates(
        coordinates: points,
        padding: const EdgeInsets.fromLTRB(45, 170, 70, 90),
        maxZoom: 16.0,
      ),
    );
  }

  // ===================================================
  // Event details bottom sheet
  // ===================================================

  void _showEventDetails(List<EventMapLocation> locations) {
    if (!mounted || locations.isEmpty) return;

    final userId = ref.read(eventUserIdProvider);

    if (userId == null || FirebaseAuth.instance.currentUser?.uid != userId) {
      return;
    }

    final ownedLocations = locations.where((item) {
      return item.event.userId == userId;
    }).toList();

    if (ownedLocations.isEmpty) return;

    final eventIds = ownedLocations.map((item) => item.event.eventId).toSet();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) {
        return Consumer(
          builder: (context, sheetRef, child) {
            final currentUserId = sheetRef.watch(eventUserIdProvider);

            // Do not expose previous user details
            // after authentication changes.
            if (currentUserId != userId ||
                FirebaseAuth.instance.currentUser?.uid != userId) {
              return SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('This event is no longer available.'),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: () {
                          Navigator.of(context).pop();
                        },
                        child: const Text('Close'),
                      ),
                    ],
                  ),
                ),
              );
            }

            // Use the latest visible event information.
            final currentLocations = sheetRef.watch(
              visibleEventLocationsProvider,
            );

            final selectedLocations = currentLocations.where((item) {
              return eventIds.contains(item.event.eventId) &&
                  item.event.userId == userId;
            }).toList();

            if (selectedLocations.isEmpty) {
              final mapState = sheetRef.watch(mapStateProvider);

              return SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (mapState.isBusy)
                        const CircularProgressIndicator()
                      else
                        const Text('This event is no longer available.'),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: () {
                          Navigator.of(context).pop();
                        },
                        child: const Text('Close'),
                      ),
                    ],
                  ),
                ),
              );
            }

            return EventMapDetailsSheet(locations: selectedLocations);
          },
        );
      },
    );
  }

  // ===================================================
  // Build Event / Appointment markers
  // ===================================================

  List<Marker> _buildEventMarkers(List<List<EventMapLocation>> groups) {
    return groups.where((group) => group.isNotEmpty).map((group) {
      return Marker(
        point: group.first.location.toLatLng(),
        width: 56,
        height: 56,
        alignment: Alignment.topCenter,
        child: EventMarkerWidget(
          locations: group,
          onTap: () => _showEventDetails(group),
        ),
      );
    }).toList();
  }

  // ===================================================
  // Existing blue GPS marker
  // ===================================================

  Widget _buildCurrentLocationMarker() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.blue.withValues(alpha: 0.15),
        shape: BoxShape.circle,
        border: Border.all(
          color: Colors.blue.withValues(alpha: 0.35),
          width: 1,
        ),
      ),
      child: Center(
        child: Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            color: Colors.blue,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
          ),
        ),
      ),
    );
  }

  // ===================================================
  // Event loading and error status
  // ===================================================

  Widget _buildEventStatus({
    required MapState mapState,
    required String? userId,
    required int visibleEventCount,
  }) {
    String message;
    Color color;
    IconData icon;

    final isLoading =
        userId != null && (mapState.isBusy || mapState.userId != userId);

    if (userId == null) {
      message = 'Sign in to view events.';
      color = Colors.grey;
      icon = Icons.info_outline;
    } else if (isLoading) {
      message = 'Loading event locations...';
      color = Colors.blue;
      icon = Icons.sync;
    } else if (mapState.eventError != null) {
      message = mapState.eventError!;
      color = Colors.red;
      icon = Icons.error_outline;
    } else if (mapState.totalMapEvents == 0) {
      message = 'No events or appointments.';
      color = Colors.grey;
      icon = Icons.event_busy;
    } else if (mapState.failedEventCount > 0) {
      message =
          '$visibleEventCount of '
          '${mapState.totalMapEvents} '
          'locations available.\n'
          '${mapState.failedEventCount} '
          'location(s) unavailable.';

      color = Colors.orange;
      icon = Icons.warning_amber;
    } else {
      message = '$visibleEventCount event location(s)';

      color = Colors.green;
      icon = Icons.check_circle_outline;
    }

    return Card(
      margin: EdgeInsets.zero,
      elevation: 3,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          children: [
            if (isLoading)
              const SizedBox(
                width: 19,
                height: 19,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else
              Icon(icon, color: color, size: 21),
            const SizedBox(width: 8),
            Expanded(
              child: Text(message, style: const TextStyle(fontSize: 12)),
            ),
          ],
        ),
      ),
    );
  }

  // ===================================================
  // Dispose UI resources
  // ===================================================

  @override
  void dispose() {
    _mapController.dispose();

    // Riverpod automatically disposes the repository
    // and temporary map state when no longer used.
    super.dispose();
  }

  // ===================================================
  // Build Map Screen
  // ===================================================

  @override
  Widget build(BuildContext context) {
    final userId = ref.watch(eventUserIdProvider);

    // Read all map state from Riverpod.
    final mapState = ref.watch(mapStateProvider);

    final visibleLocations = ref.watch(visibleEventLocationsProvider);

    final groupedLocations = ref.watch(groupedEventLocationsProvider);

    // Only display GPS state for the current user.
    final isCurrentUser =
        userId != null &&
        mapState.userId == userId &&
        FirebaseAuth.instance.currentUser?.uid == userId;

    final currentLocation = isCurrentUser ? mapState.currentLocation : null;
    final eventMarkers = isCurrentUser
        ? _buildEventMarkers(groupedLocations)
        : <Marker>[];

    return AppScaffold(
      title: 'Map',
      actions: [
        // Fit all event locations
        IconButton(
          tooltip: 'Fit Event Locations',
          onPressed: _mapReady && visibleLocations.isNotEmpty
              ? _fitEventLocations
              : null,
          icon: const Icon(Icons.zoom_out_map),
        ),

        // Refresh event locations
        IconButton(
          tooltip: 'Refresh Events',
          onPressed: isCurrentUser && !mapState.isRefreshingEvents
              ? _refreshEvents
              : null,
          icon: mapState.isRefreshingEvents
              ? const SizedBox(
                  width: 21,
                  height: 21,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.refresh),
        ),
      ],

      body: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxHeight < 360;
          return Stack(
            children: [
              // Existing OpenStreetMap implementation
              FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: const LatLng(
                    MapConfig.initialLatitude,
                    MapConfig.initialLongitude,
                  ),
                  initialZoom: MapConfig.initialZoom,
                  minZoom: MapConfig.minZoom,
                  maxZoom: MapConfig.maxZoom,
                  onMapReady: () {
                    if (mounted) {
                      setState(() {
                        _mapReady = true;
                      });
                    }
                  },
                ),
                children: [
                  // OpenStreetMap tile layer
                  TileLayer(
                    urlTemplate: MapConfig.tileUrl,
                    userAgentPackageName: MapConfig.userAgentPackageName,
                    maxNativeZoom: 19,
                  ),

                  // Current GPS location marker
                  if (currentLocation != null)
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: currentLocation.toLatLng(),
                          width: 60,
                          height: 60,
                          child: _buildCurrentLocationMarker(),
                        ),
                      ],
                    ),

                  // Event and Appointment markers
                  if (eventMarkers.isNotEmpty)
                    MarkerLayer(markers: eventMarkers),
                ],
              ),

              // Event loading and status information
              Positioned(
                top: 12,
                left: 12,
                right: 76,
                child: _buildEventStatus(
                  mapState: mapState,
                  userId: userId,
                  visibleEventCount: visibleLocations.length,
                ),
              ),

              // Existing map legend
              Positioned(
                top: compact ? 76 : 100,
                left: 12,
                child: const MapLegend(),
              ),

              // Existing zoom controls
              Positioned(
                top: 16,
                right: 16,
                child: Column(
                  children: [
                    FloatingActionButton.small(
                      heroTag: 'mapZoomIn',
                      tooltip: 'Zoom in',
                      onPressed: _mapReady ? () => _changeZoom(1) : null,
                      child: const Icon(Icons.add),
                    ),
                    const SizedBox(height: 8),
                    FloatingActionButton.small(
                      heroTag: 'mapZoomOut',
                      tooltip: 'Zoom out',
                      onPressed: _mapReady ? () => _changeZoom(-1) : null,
                      child: const Icon(Icons.remove),
                    ),
                  ],
                ),
              ),

              // Existing OpenStreetMap attribution
              Positioned(
                right: 0,
                bottom: 0,
                child: SafeArea(
                  top: false,
                  left: false,
                  right: false,
                  child: ColoredBox(
                    color: Colors.white,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      child: Text(
                        MapConfig.attribution,
                        style: const TextStyle(
                          color: Colors.black87,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // Existing GPS My Location button
              Positioned(
                right: 16,
                bottom: 40,
                child: SafeArea(
                  top: false,
                  child: FloatingActionButton(
                    heroTag: 'mapCurrentLocation',
                    tooltip: 'My Location',
                    onPressed:
                        _mapReady && isCurrentUser && !mapState.isLocating
                        ? _getCurrentLocation
                        : null,
                    child: mapState.isLocating
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(strokeWidth: 3),
                          )
                        : const Icon(Icons.my_location),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
