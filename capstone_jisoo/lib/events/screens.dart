import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'models.dart';
import 'repository.dart';
import 'widgets.dart';

// Add event screen.
class AddEventScreen extends StatelessWidget {
  const AddEventScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const EventFormScreen();
  }
}

// Edit event screen.
class EditEventScreen extends StatelessWidget {
  final Event event;

  const EditEventScreen({super.key, required this.event});

  @override
  Widget build(BuildContext context) {
    return EventFormScreen(existingEvent: event);
  }
}

// Shared form for creating and updating events.
class EventFormScreen extends ConsumerStatefulWidget {
  final Event? existingEvent;

  const EventFormScreen({super.key, this.existingEvent});

  @override
  ConsumerState<EventFormScreen> createState() => _EventFormScreenState();
}

class _EventFormScreenState extends ConsumerState<EventFormScreen> {
  final _formKey = GlobalKey<FormState>();

  final _titleController = TextEditingController();
  final _locationController = TextEditingController();

  String _eventType = 'event';

  DateTime? _selectedDate;
  TimeOfDay? _selectedTime;

  bool _reminderEnabled = false;

  DateTime? _reminderDate;
  TimeOfDay? _reminderTime;

  bool _isSaving = false;

  String? _eventId;

  bool get _isEditing => widget.existingEvent != null;

  @override
  void initState() {
    super.initState();

    final event = widget.existingEvent;

    if (event != null) {
      _eventId = event.eventId;

      _titleController.text = event.title;
      _locationController.text = event.location;

      _eventType = event.type;

      final eventTime = event.timeInfo.toLocal();

      _selectedDate = DateTime(eventTime.year, eventTime.month, eventTime.day);

      _selectedTime = TimeOfDay.fromDateTime(eventTime);

      if (event.reminderTime != null) {
        final reminder = event.reminderTime!.toLocal();

        _reminderEnabled = true;

        _reminderDate = DateTime(reminder.year, reminder.month, reminder.day);

        _reminderTime = TimeOfDay.fromDateTime(reminder);
      }
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _locationController.dispose();

    super.dispose();
  }

  // Generate a unique ID for new events only.
  String _generateEventId() {
    final random = Random.secure();

    final randomPart = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();

    return '${DateTime.now().microsecondsSinceEpoch}_$randomPart';
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  // Select a date.
  Future<DateTime?> _pickDate(DateTime? selected) async {
    final now = DateTime.now();

    final today = DateTime(now.year, now.month, now.day);

    final firstDate = selected != null && selected.isBefore(today)
        ? selected
        : today;

    final defaultLastDate = DateTime(now.year + 10, 12, 31);

    final lastDate = selected != null && selected.isAfter(defaultLastDate)
        ? selected
        : defaultLastDate;

    return await showDatePicker(
      context: context,
      initialDate: selected ?? today,
      firstDate: firstDate,
      lastDate: lastDate,
    );
  }

  Future<void> _selectDate() async {
    final date = await _pickDate(_selectedDate);

    if (!mounted || date == null) return;

    setState(() {
      _selectedDate = date;
    });
  }

  Future<void> _selectTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: _selectedTime ?? TimeOfDay.now(),
    );

    if (!mounted || time == null) return;

    setState(() {
      _selectedTime = time;
    });
  }

  Future<void> _selectReminderDate() async {
    final date = await _pickDate(_reminderDate);

    if (!mounted || date == null) return;

    setState(() {
      _reminderDate = date;
    });
  }

  Future<void> _selectReminderTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: _reminderTime ?? TimeOfDay.now(),
    );

    if (!mounted || time == null) return;

    setState(() {
      _reminderTime = time;
    });
  }

  DateTime _combineDateTime(DateTime date, TimeOfDay time) {
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  // Create or update an event.
  Future<void> _saveEvent() async {
    if (_isSaving) return;

    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (_selectedDate == null || _selectedTime == null) {
      _showMessage('Please select the event date and time.');
      return;
    }

    final eventDateTime = _combineDateTime(_selectedDate!, _selectedTime!);

    final originalEvent = widget.existingEvent;

    final unchangedEventTime =
        originalEvent != null &&
        eventDateTime.isAtSameMomentAs(originalEvent.timeInfo);

    if (!unchangedEventTime && !eventDateTime.isAfter(DateTime.now())) {
      _showMessage('Event time must be in the future.');
      return;
    }

    DateTime? reminderDateTime;

    if (_reminderEnabled) {
      if (_reminderDate == null || _reminderTime == null) {
        _showMessage('Please select the reminder date and time.');
        return;
      }

      reminderDateTime = _combineDateTime(_reminderDate!, _reminderTime!);

      final originalReminder = originalEvent?.reminderTime;

      final unchangedReminder =
          originalReminder != null &&
          reminderDateTime.isAtSameMomentAs(originalReminder);

      if (!unchangedReminder && !reminderDateTime.isAfter(DateTime.now())) {
        _showMessage('Reminder time must be in the future.');
        return;
      }

      if (!reminderDateTime.isBefore(eventDateTime)) {
        _showMessage('Reminder must be before the event time.');
        return;
      }
    }

    final userId = ref.read(eventUserIdProvider);

    if (userId == null) {
      _showMessage('Please log in first.');
      return;
    }

    if (originalEvent != null && originalEvent.userId != userId) {
      _showMessage('Unauthorized event update.');
      return;
    }

    setState(() {
      _isSaving = true;
    });

    try {
      _eventId ??= _generateEventId();

      final event = Event(
        eventId: _eventId!,
        title: _titleController.text.trim(),
        type: _eventType,
        location: _locationController.text.trim(),
        timeInfo: eventDateTime,
        reminderTime: reminderDateTime,
        userId: userId,
      );

      final repository = ref.read(eventRepositoryProvider);

      final existing = await repository.getOfflineEventById(event.eventId);

      if (!mounted) return;

      if (ref.read(eventUserIdProvider) != userId) {
        throw StateError('Authenticated user changed.');
      }

      final notifier = ref.read(eventListProvider.notifier);

      if (_isEditing) {
        if (existing == null) {
          throw StateError('Event no longer exists.');
        }

        await notifier.updateEvent(event);
      } else {
        // Prevent duplicate creation after a failed save.
        if (existing == null) {
          await notifier.createEvent(event);
        } else {
          await notifier.updateEvent(event);
        }
      }

      if (!mounted) return;

      if (ref.read(eventUserIdProvider) != userId) {
        throw StateError('Authenticated user changed.');
      }

      final savedEvent = await repository.getOfflineEventById(event.eventId);

      if (savedEvent == null ||
          savedEvent.title != event.title ||
          savedEvent.type != event.type ||
          savedEvent.location != event.location ||
          !savedEvent.timeInfo.isAtSameMomentAs(event.timeInfo) ||
          savedEvent.reminderTime?.millisecondsSinceEpoch !=
              event.reminderTime?.millisecondsSinceEpoch) {
        throw StateError('Unable to verify the saved event.');
      }

      final pending = await repository.getPendingOperations();

      final waitingForSync = pending.any(
        (operation) => operation['eventId'] == event.eventId,
      );

      if (!mounted) return;

      final String message;

      if (_isEditing) {
        message = waitingForSync
            ? 'Event updated locally. Waiting for synchronization.'
            : 'Event updated successfully!';
      } else {
        message = waitingForSync
            ? 'Event saved locally. Waiting for synchronization.'
            : 'Event added successfully!';
      }

      setState(() {
        _isSaving = false;
      });

      Navigator.pop(context, message);
    } catch (error) {
      if (!mounted) return;

      _showMessage('Unable to complete event saving: $error');
    } finally {
      if (mounted && _isSaving) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dateFormat = DateFormat('MM/dd/yyyy');

    return PopScope(
      canPop: !_isSaving,
      child: Scaffold(
        appBar: AppBar(title: Text(_isEditing ? 'Edit Event' : 'Add Event')),

        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: _titleController,
                    enabled: !_isSaving,
                    decoration: const InputDecoration(
                      labelText: 'Title',
                      hintText: 'Enter event title',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Please enter a title';
                      }

                      return null;
                    },
                  ),

                  const SizedBox(height: 16),

                  DropdownButtonFormField<String>(
                    initialValue: _eventType,
                    decoration: const InputDecoration(
                      labelText: 'Type',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'event', child: Text('Event')),
                      DropdownMenuItem(
                        value: 'appointment',
                        child: Text('Appointment'),
                      ),
                      DropdownMenuItem(
                        value: 'deadline',
                        child: Text('Deadline'),
                      ),
                    ],
                    onChanged: _isSaving
                        ? null
                        : (value) {
                            if (value == null) return;

                            setState(() {
                              _eventType = value;
                            });
                          },
                  ),

                  const SizedBox(height: 16),

                  TextFormField(
                    controller: _locationController,
                    enabled: !_isSaving,
                    keyboardType: TextInputType.streetAddress,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Location',
                      hintText: 'Enter full street address',
                      border: OutlineInputBorder(),
                      suffixIcon: Icon(Icons.location_on),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Please enter a location';
                      }

                      return null;
                    },
                  ),

                  const SizedBox(height: 16),

                  EventDateTimeField(
                    label: 'Event Date',
                    value: _selectedDate == null
                        ? 'Select date'
                        : dateFormat.format(_selectedDate!),
                    icon: Icons.calendar_today,
                    onTap: _isSaving ? null : _selectDate,
                  ),

                  const SizedBox(height: 16),

                  EventDateTimeField(
                    label: 'Event Time',
                    value: _selectedTime == null
                        ? 'Select time'
                        : _selectedTime!.format(context),
                    icon: Icons.access_time,
                    onTap: _isSaving ? null : _selectTime,
                  ),

                  const SizedBox(height: 16),

                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Set Reminder'),
                    value: _reminderEnabled,
                    onChanged: _isSaving
                        ? null
                        : (value) {
                            setState(() {
                              _reminderEnabled = value;

                              if (!value) {
                                _reminderDate = null;
                                _reminderTime = null;
                              }
                            });
                          },
                  ),

                  if (_reminderEnabled) ...[
                    const SizedBox(height: 12),

                    EventDateTimeField(
                      label: 'Reminder Date',
                      value: _reminderDate == null
                          ? 'Select reminder date'
                          : dateFormat.format(_reminderDate!),
                      icon: Icons.calendar_today,
                      onTap: _isSaving ? null : _selectReminderDate,
                    ),

                    const SizedBox(height: 16),

                    EventDateTimeField(
                      label: 'Reminder Time',
                      value: _reminderTime == null
                          ? 'Select reminder time'
                          : _reminderTime!.format(context),
                      icon: Icons.notifications,
                      onTap: _isSaving ? null : _selectReminderTime,
                    ),
                  ],

                  const SizedBox(height: 24),

                  ElevatedButton(
                    onPressed: _isSaving ? null : _saveEvent,
                    child: _isSaving
                        ? const SizedBox(
                            height: 22,
                            width: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(_isEditing ? 'Update Event' : 'Save Event'),
                  ),

                  const SizedBox(height: 10),

                  OutlinedButton(
                    onPressed: _isSaving ? null : () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// Event list and management screen.
class EventListScreen extends ConsumerStatefulWidget {
  const EventListScreen({super.key});

  @override
  ConsumerState<EventListScreen> createState() => _EventListScreenState();
}

class _EventListScreenState extends ConsumerState<EventListScreen> {
  bool _isBusy = false;

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  // Open the add event screen.
  Future<void> _openAddEvent() async {
    final message = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (context) => const AddEventScreen()),
    );

    if (!mounted) return;

    if (message != null) {
      _showMessage(message);
    }
  }

  // Open the event detail screen.
  Future<void> _openEventDetails(Event event) async {
    final message = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (context) => EventDetailScreen(eventId: event.eventId),
      ),
    );
    if (!mounted) return;
    if (message != null) _showMessage(message);
  }

  // Open the edit event screen.
  Future<void> _openEditEvent(Event event) async {
    final message = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (context) => EditEventScreen(event: event)),
    );

    if (!mounted) return;

    if (message != null) {
      _showMessage(message);
    }
  }

  // Confirm and delete an event.
  Future<void> _deleteEvent(Event event) async {
    if (_isBusy) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Delete Event?'),
          content: Text(
            'Are you sure you want to delete '
            '"${event.title}"?\n\n'
            'This action cannot be undone.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Cancel'),
            ),

            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Delete', style: TextStyle(color: Colors.red)),
            ),
          ],
        );
      },
    );

    if (!mounted || confirmed != true || _isBusy) {
      return;
    }

    final userId = ref.read(eventUserIdProvider);

    if (userId == null || event.userId != userId) {
      _showMessage('Unauthorized event deletion.');
      return;
    }

    setState(() {
      _isBusy = true;
    });

    try {
      final repository = ref.read(eventRepositoryProvider);

      await ref.read(eventListProvider.notifier).deleteEvent(event.eventId);

      if (!mounted) return;

      if (ref.read(eventUserIdProvider) != userId) {
        throw StateError('Authenticated user changed.');
      }

      final remaining = await repository.getOfflineEventById(event.eventId);

      if (remaining != null) {
        throw StateError('Unable to verify event deletion.');
      }

      final pending = await repository.getPendingOperations();

      final waitingForSync = pending.any(
        (operation) => operation['eventId'] == event.eventId,
      );

      if (!mounted) return;

      _showMessage(
        waitingForSync
            ? 'Event deleted locally. Waiting for synchronization.'
            : 'Event deleted successfully!',
      );
    } catch (error) {
      if (!mounted) return;

      _showMessage('Unable to complete event deletion: $error');
    } finally {
      if (mounted) {
        setState(() {
          _isBusy = false;
        });
      }
    }
  }

  Future<void> _refreshEvents() async {
    if (_isBusy) return;

    await ref.read(eventListProvider.notifier).refreshEvents();
  }

  @override
  Widget build(BuildContext context) {
    final userId = ref.watch(eventUserIdProvider);

    final eventsAsync = ref.watch(eventListProvider);

    final pendingAsync = ref.watch(eventPendingProvider);

    final pendingOperations =
        pendingAsync.valueOrNull ?? <Map<String, dynamic>>[];

    final pendingIds = pendingOperations
        .map((operation) => operation['eventId'])
        .whereType<String>()
        .toSet();

    return PopScope(
      canPop: !_isBusy,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('My Events'),
          actions: [
            IconButton(
              onPressed: _isBusy ? null : _refreshEvents,
              icon: const Icon(Icons.refresh),
              tooltip: 'Refresh Events',
            ),
          ],
        ),

        body: userId == null
            ? const Center(child: Text('Please log in first.'))
            : eventsAsync.when(
                loading: () {
                  return const Center(child: CircularProgressIndicator());
                },

                error: (error, stackTrace) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'Unable to load events:\n$error',
                            textAlign: TextAlign.center,
                          ),

                          const SizedBox(height: 16),

                          ElevatedButton(
                            onPressed: _isBusy ? null : _refreshEvents,
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  );
                },

                data: (events) {
                  final sortedEvents =
                      events.where((event) => event.userId == userId).toList()
                        ..sort((a, b) => a.timeInfo.compareTo(b.timeInfo));

                  if (sortedEvents.isEmpty) {
                    return const Center(
                      child: Text(
                        'No events found.\n'
                        'Tap Add Event to create one.',
                        textAlign: TextAlign.center,
                      ),
                    );
                  }

                  return RefreshIndicator(
                    onRefresh: _refreshEvents,
                    child: ListView.builder(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
                      itemCount: sortedEvents.length,
                      itemBuilder: (context, index) {
                        final event = sortedEvents[index];

                        return EventCard(
                          key: ValueKey(event.eventId),
                          event: event,
                          pendingSync: pendingIds.contains(event.eventId),
                          onTap: _isBusy
                              ? null
                              : () => _openEventDetails(event),
                          onEdit: _isBusy ? null : () => _openEditEvent(event),
                          onDelete: _isBusy ? null : () => _deleteEvent(event),
                        );
                      },
                    ),
                  );
                },
              ),

        floatingActionButton: userId == null
            ? null
            : FloatingActionButton.extended(
                onPressed: _isBusy ? null : _openAddEvent,
                icon: const Icon(Icons.add),
                label: const Text('Add Event'),
              ),
      ),
    );
  }
}

// Read and manage a single event by its stable ID.
class EventDetailScreen extends ConsumerStatefulWidget {
  final String eventId;

  const EventDetailScreen({super.key, required this.eventId});

  @override
  ConsumerState<EventDetailScreen> createState() => _EventDetailScreenState();
}

class _EventDetailScreenState extends ConsumerState<EventDetailScreen> {
  bool _isBusy = false;

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _edit(Event event) async {
    if (_isBusy || ref.read(eventUserIdProvider) != event.userId) return;
    final message = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => EditEventScreen(event: event)),
    );
    if (!mounted) return;
    if (message != null) {
      ref.invalidate(eventDetailProvider(widget.eventId));
      ref.invalidate(eventPendingProvider);
      _showMessage(message);
    }
  }

  Future<void> _delete(Event event) async {
    if (_isBusy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Event?'),
        content: Text(
          'Are you sure you want to delete "${event.title}"?\n\n'
          'This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || _isBusy) return;
    final userId = ref.read(eventUserIdProvider);
    if (userId == null || userId != event.userId) {
      _showMessage('Unauthorized event deletion.');
      return;
    }
    setState(() => _isBusy = true);
    try {
      final repository = ref.read(eventRepositoryProvider);
      await ref.read(eventListProvider.notifier).deleteEvent(event.eventId);
      if (!mounted) return;
      if (ref.read(eventUserIdProvider) != userId) {
        throw StateError('Authenticated user changed.');
      }
      final remaining = await repository.getOfflineEventById(event.eventId);

      if (remaining != null) {
        throw StateError('Unable to verify event deletion.');
      }
      final pending = await repository.getPendingOperations();
      if (!mounted) return;
      if (ref.read(eventUserIdProvider) != userId) {
        throw StateError('Authenticated user changed.');
      }
      final waiting = pending.any((op) => op['eventId'] == event.eventId);
      setState(() => _isBusy = false);
      Navigator.pop(
        context,
        waiting
            ? 'Event deleted locally. Waiting for synchronization.'
            : 'Event deleted successfully!',
      );
    } catch (error) {
      if (mounted) _showMessage('Unable to complete event deletion: $error');
    } finally {
      if (mounted && _isBusy) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final userId = ref.watch(eventUserIdProvider);
    final detail = ref.watch(eventDetailProvider(widget.eventId));
    final pending = ref.watch(eventPendingProvider);
    final dateFormat = DateFormat('MM/dd/yyyy');
    final timeFormat = DateFormat('h:mm a');
    final reminderFormat = DateFormat('MM/dd/yyyy h:mm a');

    return PopScope(
      canPop: !_isBusy,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Event Details'),
          actions: [
            IconButton(
              tooltip: 'Refresh Event',
              onPressed: _isBusy
                  ? null
                  : () {
                      ref.invalidate(eventDetailProvider(widget.eventId));
                      ref.invalidate(eventPendingProvider);
                    },
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: _isBusy
            ? const Center(child: CircularProgressIndicator())
            : userId == null
            ? const Center(child: Text('Please log in first.'))
            : detail.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, stack) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Unable to load event:\n$error',
                          textAlign: TextAlign.center,
                        ),
                        ElevatedButton(
                          onPressed: () => ref.invalidate(
                            eventDetailProvider(widget.eventId),
                          ),
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                ),
                data: (event) {
                  if (event == null || event.userId != userId) {
                    return const Center(child: Text('Event not found.'));
                  }
                  final waiting =
                      pending.valueOrNull?.any(
                        (op) => op['eventId'] == event.eventId,
                      ) ??
                      false;
                  final status = pending.isLoading
                      ? 'Checking synchronization...'
                      : pending.hasError
                      ? 'Synchronization status unavailable'
                      : waiting
                      ? 'Waiting for synchronization'
                      : 'Synchronized';
                  return SafeArea(
                    child: ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        Icon(
                          eventTypeIcon(event.type),
                          size: 56,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          event.title,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        Center(
                          child: Chip(label: Text(eventTypeLabel(event.type))),
                        ),
                        const Divider(),
                        EventDetailField(
                          label: 'Location',
                          value: event.location,
                          icon: Icons.location_on,
                        ),
                        EventDetailField(
                          label: 'Event Date',
                          value: dateFormat.format(event.timeInfo.toLocal()),
                          icon: Icons.calendar_today,
                        ),
                        EventDetailField(
                          label: 'Event Time',
                          value: timeFormat.format(event.timeInfo.toLocal()),
                          icon: Icons.access_time,
                        ),
                        EventDetailField(
                          label: 'Reminder',
                          value: event.reminderTime == null
                              ? 'None'
                              : reminderFormat.format(
                                  event.reminderTime!.toLocal(),
                                ),
                          icon: Icons.notifications,
                        ),
                        EventDetailField(
                          label: 'Synchronization',
                          value: status,
                          icon: waiting
                              ? Icons.cloud_upload_outlined
                              : Icons.cloud_outlined,
                          color: waiting ? Colors.orange : null,
                        ),
                        const Divider(),
                        const SizedBox(height: 16),
                        ElevatedButton.icon(
                          onPressed: () => _edit(event),
                          icon: const Icon(Icons.edit),
                          label: const Text('Edit Event'),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: () => _delete(event),
                          icon: const Icon(Icons.delete, color: Colors.red),
                          label: const Text(
                            'Delete Event',
                            style: TextStyle(color: Colors.red),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }
}

// Weekly calendar using the existing event repository.
class WeeklyCalendarScreen extends ConsumerStatefulWidget {
  const WeeklyCalendarScreen({super.key});

  @override
  ConsumerState<WeeklyCalendarScreen> createState() =>
      _WeeklyCalendarScreenState();
}

class _WeeklyCalendarScreenState extends ConsumerState<WeeklyCalendarScreen> {
  DateTime _selected = DateUtils.dateOnly(DateTime.now());

  DateTime _shift(DateTime date, int days) =>
      DateTime(date.year, date.month, date.day + days);

  DateTime get _monday => _shift(_selected, 1 - _selected.weekday);

  Future<void> _refresh() async {
    await ref.read(eventListProvider.notifier).refreshEvents();
    if (mounted) {
      ref.invalidate(eventPendingProvider);
    }
  }

  Future<void> _open(Widget screen) async {
    final message = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => screen),
    );
    if (!mounted) return;
    if (message != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final userId = ref.watch(eventUserIdProvider);
    final events = ref.watch(eventListProvider);
    final pending = ref.watch(eventPendingProvider);
    final days = List.generate(7, (i) => _shift(_monday, i));
    final today = DateUtils.dateOnly(DateTime.now());
    final range = DateFormat('MMM d, yyyy');
    return Scaffold(
      appBar: AppBar(
        title: const Text('Weekly Calendar'),
        actions: [
          IconButton(
            onPressed: userId == null ? null : _refresh,
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh Events',
          ),
        ],
      ),
      body: userId == null
          ? const Center(child: Text('Please log in first.'))
          : events.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, stack) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Unable to load events:\n$error'),
                      ElevatedButton(
                        onPressed: _refresh,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ),
              data: (items) {
                final owned = items.where((e) => e.userId == userId).toList();
                List<Event> onDay(DateTime day) =>
                    owned
                        .where(
                          (e) => DateUtils.isSameDay(e.timeInfo.toLocal(), day),
                        )
                        .toList()
                      ..sort((a, b) => a.timeInfo.compareTo(b.timeInfo));
                final selectedEvents = onDay(_selected);
                final pendingIds =
                    pending.valueOrNull
                        ?.map((op) => op['eventId'])
                        .whereType<String>()
                        .toSet() ??
                    <String>{};
                return SafeArea(
                  child: RefreshIndicator(
                    onRefresh: _refresh,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 100),
                      children: [
                        Row(
                          children: [
                            IconButton(
                              tooltip: 'Previous week',
                              icon: const Icon(Icons.chevron_left),
                              onPressed: () => setState(
                                () => _selected = _shift(_selected, -7),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                '${range.format(days.first)} - ${range.format(days.last)}',
                                textAlign: TextAlign.center,
                              ),
                            ),
                            IconButton(
                              tooltip: 'Next week',
                              icon: const Icon(Icons.chevron_right),
                              onPressed: () => setState(
                                () => _selected = _shift(_selected, 7),
                              ),
                            ),
                          ],
                        ),
                        Center(
                          child: TextButton(
                            onPressed: () => setState(
                              () => _selected = DateUtils.dateOnly(
                                DateTime.now(),
                              ),
                            ),
                            child: const Text('Today'),
                          ),
                        ),
                        Row(
                          children: [
                            for (final day in days)
                              Expanded(
                                child: CalendarDayTile(
                                  date: day,
                                  selected: DateUtils.isSameDay(day, _selected),
                                  today: DateUtils.isSameDay(day, today),
                                  count: onDay(day).length,
                                  onTap: () => setState(() => _selected = day),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        const CalendarLegend(),
                        const Divider(),
                        Text(
                          DateFormat('EEEE, MMMM d, yyyy').format(_selected),
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text('${selectedEvents.length} scheduled item(s)'),
                        const SizedBox(height: 12),
                        if (selectedEvents.isEmpty)
                          const Padding(
                            padding: EdgeInsets.all(24),
                            child: Center(
                              child: Text('No events scheduled for this day.'),
                            ),
                          ),
                        for (final event in selectedEvents)
                          CalendarEventCard(
                            event: event,
                            pendingSync: pendingIds.contains(event.eventId),
                            statusUnknown:
                                pending.isLoading || pending.hasError,
                            onTap: () => _open(
                              EventDetailScreen(eventId: event.eventId),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
      floatingActionButton: userId == null
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _open(const AddEventScreen()),
              icon: const Icon(Icons.add),
              label: const Text('Add Event'),
            ),
    );
  }
}
