import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../events/models.dart';
import 'models.dart';

// RAF3 Step 6: Event marker color
Color eventMarkerColor(String type) {
  switch (type) {
    case Event.appointmentType:
      return Colors.red;
    case Event.eventType:
      return Colors.purple;
    default:
      return Colors.grey;
  }
}

// RAF3 Step 6: Event marker icon
IconData eventMarkerIcon(String type) {
  switch (type) {
    case Event.appointmentType:
      return Icons.people;
    case Event.eventType:
      return Icons.event;
    default:
      return Icons.location_on;
  }
}

// Event type display label
String mapEventTypeLabel(String type) {
  switch (type) {
    case Event.appointmentType:
      return 'Appointment';
    case Event.eventType:
      return 'Event';
    case Event.deadlineType:
      return 'Deadline';
    default:
      return type;
  }
}

// RAF3 Step 6: Event / Appointment marker widget
class EventMarkerWidget extends StatelessWidget {
  final List<EventMapLocation> locations;
  final VoidCallback onTap;

  const EventMarkerWidget({
    super.key,
    required this.locations,
    required this.onTap,
  }) : assert(locations.length > 0);

  @override
  Widget build(BuildContext context) {
    final event = locations.first.event;
    final hasMultipleEvents = locations.length > 1;

    final hasMixedTypes = locations.any(
      (item) => item.event.type != event.type,
    );

    final color = hasMixedTypes
        ? Colors.deepOrange
        : eventMarkerColor(event.type);

    final icon = hasMixedTypes ? Icons.event_note : eventMarkerIcon(event.type);

    return Semantics(
      button: true,
      label: hasMultipleEvents
          ? '${locations.length} scheduled items'
          : event.title,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned(
              bottom: 0,
              child: Icon(
                Icons.location_on,
                size: 52,
                color: color,
                shadows: const [
                  Shadow(
                    color: Colors.black38,
                    blurRadius: 4,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
            ),
            Positioned(
              top: 13,
              child: Icon(icon, color: Colors.white, size: 21),
            ),
            if (hasMultipleEvents)
              Positioned(
                top: 0,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: Colors.black87,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 1.5),
                  ),
                  child: Text(
                    '${locations.length}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// RAF3 Step 6: Individual event information
class EventMapDetailCard extends StatelessWidget {
  final EventMapLocation eventMapLocation;

  const EventMapDetailCard({super.key, required this.eventMapLocation});

  Widget _buildDetailRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 21),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 3),
                SelectableText(value),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final event = eventMapLocation.event;
    final localTime = event.timeInfo.toLocal();
    final color = eventMarkerColor(event.type);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(eventMarkerIcon(event.type), color: color, size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    event.title,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ],
            ),
            const Divider(),
            _buildDetailRow(
              Icons.category,
              'Type',
              mapEventTypeLabel(event.type),
            ),
            _buildDetailRow(Icons.location_on, 'Location', event.location),
            _buildDetailRow(
              Icons.calendar_today,
              'Date',
              DateFormat('MMMM d, yyyy').format(localTime),
            ),
            _buildDetailRow(
              Icons.access_time,
              'Time',
              DateFormat('h:mm a').format(localTime),
            ),
          ],
        ),
      ),
    );
  }
}

// RAF3 Step 6: Event marker details bottom sheet
class EventMapDetailsSheet extends StatelessWidget {
  final List<EventMapLocation> locations;

  const EventMapDetailsSheet({super.key, required this.locations});

  @override
  Widget build(BuildContext context) {
    final sortedLocations = [...locations]
      ..sort((a, b) => a.event.timeInfo.compareTo(b.event.timeInfo));

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.75,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                locations.length == 1
                    ? 'Event Details'
                    : '${locations.length} Scheduled Items',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: sortedLocations.length,
                  itemBuilder: (context, index) {
                    return EventMapDetailCard(
                      eventMapLocation: sortedLocations[index],
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Close'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// RAF3 Step 6: Map marker legend
class MapLegend extends StatelessWidget {
  const MapLegend({super.key});

  Widget _legendItem(IconData icon, Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: color, size: 17),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(fontSize: 12)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      elevation: 3,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _legendItem(Icons.event, Colors.purple, 'Event'),
            const SizedBox(height: 5),
            _legendItem(Icons.people, Colors.red, 'Appointment'),
            const SizedBox(height: 5),
            _legendItem(Icons.event_note, Colors.deepOrange, 'Mixed events'),
            const SizedBox(height: 5),
            _legendItem(Icons.my_location, Colors.blue, 'My Location'),
          ],
        ),
      ),
    );
  }
}
