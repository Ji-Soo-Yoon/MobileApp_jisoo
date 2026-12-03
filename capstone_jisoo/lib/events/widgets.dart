import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'models.dart';

class EventDateTimeField extends StatelessWidget {
  final String label, value;
  final IconData icon;
  final VoidCallback? onTap;
  const EventDateTimeField({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(8),
    child: InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        suffixIcon: Icon(icon),
      ),
      child: Text(value),
    ),
  );
}

String eventTypeLabel(String type) {
  switch (type) {
    case 'appointment':
      return 'Appointment';
    case 'deadline':
      return 'Deadline';
    default:
      return 'Event';
  }
}

IconData eventTypeIcon(String type) {
  switch (type) {
    case 'appointment':
      return Icons.people;
    case 'deadline':
      return Icons.assignment;
    default:
      return Icons.event;
  }
}

class EventCard extends StatelessWidget {
  final Event event;
  final VoidCallback? onTap, onEdit, onDelete;
  final bool pendingSync;
  const EventCard({
    super.key,
    required this.event,
    required this.onEdit,
    required this.onDelete,
    this.onTap,
    this.pendingSync = false,
  });
  String get typeLabel => eventTypeLabel(event.type);
  IconData get typeIcon => eventTypeIcon(event.type);
  @override
  Widget build(BuildContext context) {
    final dateFormat = DateFormat('MM/dd/yyyy h:mm a');
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(typeIcon),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      event.title,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (onTap != null) const Icon(Icons.chevron_right),
                ],
              ),
              const SizedBox(height: 8),
              Text('Type: $typeLabel'),
              const SizedBox(height: 6),
              Text('Location: ${event.location}'),
              const SizedBox(height: 6),
              Text(
                'Date and Time: ${dateFormat.format(event.timeInfo.toLocal())}',
              ),
              const SizedBox(height: 6),
              Text(
                event.reminderTime == null
                    ? 'Reminder: None'
                    : 'Reminder: ${dateFormat.format(event.reminderTime!.toLocal())}',
              ),
              if (pendingSync) ...[
                const SizedBox(height: 10),
                const Row(
                  children: [
                    Icon(
                      Icons.cloud_upload_outlined,
                      color: Colors.orange,
                      size: 18,
                    ),
                    SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Waiting for synchronization',
                        style: TextStyle(color: Colors.orange),
                      ),
                    ),
                  ],
                ),
              ],
              const Divider(),
              Wrap(
                alignment: WrapAlignment.end,
                children: [
                  TextButton.icon(
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit),
                    label: const Text('Edit'),
                  ),
                  TextButton.icon(
                    onPressed: onDelete,
                    icon: const Icon(Icons.delete, color: Colors.red),
                    label: const Text(
                      'Delete',
                      style: TextStyle(color: Colors.red),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class EventDetailField extends StatelessWidget {
  final String label, value;
  final IconData icon;
  final Color? color;
  const EventDetailField({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.color,
  });
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color ?? theme.colorScheme.primary),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: theme.textTheme.labelLarge),
                const SizedBox(height: 4),
                SelectableText(
                  value,
                  style: theme.textTheme.bodyLarge?.copyWith(color: color),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Color calendarTypeColor(String type) {
  switch (type) {
    case 'appointment':
      return Colors.deepPurple;
    case 'deadline':
      return Colors.deepOrange;
    default:
      return Colors.blue;
  }
}

class CalendarDayTile extends StatelessWidget {
  final DateTime date;
  final bool selected, today;
  final int count;
  final VoidCallback onTap;
  const CalendarDayTile({
    super.key,
    required this.date,
    required this.selected,
    required this.today,
    required this.count,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label:
          '${DateFormat('EEEE, MMMM d').format(date)}, $count events${today ? ', today' : ''}',
      child: Material(
        color: selected ? colors.primary : colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            margin: const EdgeInsets.all(2),
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              border: today
                  ? Border.all(
                      color: selected ? colors.onPrimary : colors.primary,
                      width: 2,
                    )
                  : null,
            ),
            child: DefaultTextStyle(
              style: TextStyle(
                color: selected ? colors.onPrimary : colors.onSurface,
                fontSize: 12,
              ),
              child: Column(
                children: [
                  Text(DateFormat('EEE').format(date)),
                  Text(
                    '${date.day}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                  Text('$count'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class CalendarLegend extends StatelessWidget {
  const CalendarLegend({super.key});
  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    spacing: 12,
    runSpacing: 8,
    children: [
      for (final type in ['event', 'appointment', 'deadline'])
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(eventTypeIcon(type), size: 16, color: calendarTypeColor(type)),
            const SizedBox(width: 4),
            Text(eventTypeLabel(type)),
          ],
        ),
    ],
  );
}

class CalendarEventCard extends StatelessWidget {
  final Event event;
  final bool pendingSync, statusUnknown;
  final VoidCallback onTap;
  const CalendarEventCard({
    super.key,
    required this.event,
    required this.pendingSync,
    required this.statusUnknown,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      onTap: onTap,
      leading: Icon(
        eventTypeIcon(event.type),
        color: calendarTypeColor(event.type),
      ),
      title: Text(event.title),
      trailing: const Icon(Icons.chevron_right),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${eventTypeLabel(event.type)} · ${DateFormat('h:mm a').format(event.timeInfo.toLocal())}',
          ),
          Text(event.location),
          if (pendingSync)
            const Text(
              'Waiting for synchronization',
              style: TextStyle(color: Colors.orange),
            )
          else if (statusUnknown)
            const Text('Synchronization status unavailable'),
        ],
      ),
    ),
  );
}
