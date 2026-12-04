import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../core/local_storage.dart';

import 'models.dart';
import 'services.dart';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();

  factory NotificationService() => _instance;

  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  final FirebaseAuth _auth = FirebaseAuth.instance;

  final LocalStorage _localStorage = LocalStorage();

  bool _initialized = false;

  Future<void> _queue = Future<void>.value();

  static const String _channelId = 'event_reminders';
  static const String _channelName = 'Event Reminders';

  // Initialize local notifications.
  Future<void> initialize() async {
    if (_initialized) {
      return;
    }

    tz_data.initializeTimeZones();

    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );

    const settings = InitializationSettings(android: androidSettings);

    await _plugin.initialize(settings);

    _initialized = true;

    debugPrint('[Notification] Initialized.');
  }

  // Request Android notification permissions.
  Future<void> requestPermissions() async {
    await initialize();

    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    if (android == null) {
      return;
    }

    await android.requestNotificationsPermission();

    await android.requestExactAlarmsPermission();
  }

  // Serialize notification operations.
  Future<void> _runSafely(Future<void> Function() operation) {
    _queue = _queue.then((_) async {
      try {
        await initialize();

        await operation();
      } catch (error) {
        debugPrint('[Notification] Operation failed: $error');
      }
    });

    return _queue;
  }

  // Check the current authenticated session.
  bool _isCurrentUser(String userId) {
    return _auth.currentUser?.uid == userId;
  }

  // Save or remove an individual cached reminder.
  Future<void> _updateReminderCache(Event event) async {
    if (!_isCurrentUser(event.userId)) {
      return;
    }

    try {
      final reminder = event.reminderTime;

      if (reminder == null || !reminder.isAfter(DateTime.now())) {
        await _localStorage.deleteCachedReminder(event.eventId);

        return;
      }

      await _localStorage.cacheReminder(
        eventId: event.eventId,
        title: event.title,
        reminderTime: reminder,
      );

      debugPrint('[ReminderCache] Saved: ${event.eventId}');
    } catch (error) {
      debugPrint('[ReminderCache] Update failed: $error');
    }
  }

  // Remove a cached reminder.
  Future<void> _removeReminderCache(String userId, String eventId) async {
    if (!_isCurrentUser(userId)) {
      return;
    }

    try {
      await _localStorage.deleteCachedReminder(eventId);

      debugPrint('[ReminderCache] Removed: $eventId');
    } catch (error) {
      debugPrint('[ReminderCache] Removal failed: $error');
    }
  }

  // Reconcile the cache with locally stored events.
  Future<void> _reconcileReminderCache(
    String userId,
    List<Event> validEvents,
  ) async {
    if (!_isCurrentUser(userId)) {
      return;
    }

    try {
      final cachedReminders = await _localStorage.getCachedReminders();

      if (!_isCurrentUser(userId)) {
        return;
      }

      final validIds = validEvents.map((event) => event.eventId).toSet();

      // Remove obsolete cached reminders.
      for (final row in cachedReminders) {
        if (!_isCurrentUser(userId)) {
          return;
        }

        final eventId = row['eventId'];

        if (eventId is String && !validIds.contains(eventId)) {
          await _localStorage.deleteCachedReminder(eventId);
        }
      }

      // Save current valid reminders.
      for (final event in validEvents) {
        if (!_isCurrentUser(userId)) {
          return;
        }

        await _updateReminderCache(event);
      }

      debugPrint(
        '[ReminderCache] Reconciled '
        '${validEvents.length} reminder(s).',
      );
    } catch (error) {
      debugPrint('[ReminderCache] Reconciliation failed: $error');
    }
  }

  // Generate a stable payload for each reminder.
  String _payload(Event event) {
    return jsonEncode({
      'userId': event.userId,
      'eventId': event.eventId,
      'title': event.title,
      'reminderTime': event.reminderTime?.toUtc().toIso8601String(),
    });
  }

  // Identify notifications belonging to an event.
  bool _matchesEvent(
    PendingNotificationRequest request,
    String userId,
    String eventId,
  ) {
    try {
      final data = jsonDecode(request.payload ?? '{}');

      return data['userId'] == userId && data['eventId'] == eventId;
    } catch (_) {
      return false;
    }
  }

  // Allocate a notification ID without collisions.
  int _allocateId(List<PendingNotificationRequest> pending) {
    final usedIds = pending.map((item) => item.id).toSet();

    int id = 1;

    while (usedIds.contains(id)) {
      id++;
    }

    return id;
  }

  // Schedule a reminder.
  Future<void> _schedule(Event event, int notificationId) async {
    final reminder = event.reminderTime;

    if (reminder == null ||
        !reminder.isAfter(DateTime.now()) ||
        !_isCurrentUser(event.userId)) {
      return;
    }

    final scheduledDate = tz.TZDateTime.from(reminder.toUtc(), tz.UTC);

    const androidDetails = AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: 'Scheduled reminders for events.',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
    );

    const details = NotificationDetails(android: androidDetails);

    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    final exactAllowed =
        await android?.canScheduleExactNotifications() ?? false;

    if (!_isCurrentUser(event.userId)) {
      return;
    }

    await _plugin.zonedSchedule(
      notificationId,
      'Event Reminder',
      event.title,
      scheduledDate,
      details,
      androidScheduleMode: exactAllowed
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      payload: _payload(event),
    );

    debugPrint(
      '[Notification] Scheduled: ${event.title} '
      'at ${reminder.toLocal()}',
    );
  }

  // Create or replace an event reminder.
  Future<void> scheduleEvent(Event event) {
    return _runSafely(() async {
      if (!_isCurrentUser(event.userId)) {
        return;
      }

      // Update the SQLite reminder cache.
      await _updateReminderCache(event);

      if (!_isCurrentUser(event.userId)) {
        return;
      }

      final pending = await _plugin.pendingNotificationRequests();

      final matching = pending.where(
        (item) => _matchesEvent(item, event.userId, event.eventId),
      );

      for (final item in matching) {
        if (!_isCurrentUser(event.userId)) {
          return;
        }

        await _plugin.cancel(item.id);
      }

      final remaining = await _plugin.pendingNotificationRequests();

      await _schedule(event, _allocateId(remaining));
    });
  }

  // Cancel an individual event reminder.
  Future<void> cancelEvent(String userId, String eventId) {
    return _runSafely(() async {
      if (!_isCurrentUser(userId)) {
        return;
      }

      final pending = await _plugin.pendingNotificationRequests();

      for (final item in pending) {
        if (!_isCurrentUser(userId)) {
          return;
        }

        if (_matchesEvent(item, userId, eventId)) {
          await _plugin.cancel(item.id);
        }
      }

      await _removeReminderCache(userId, eventId);

      debugPrint('[Notification] Cancelled event: $eventId');
    });
  }

  // Reconcile scheduled reminders with locally stored events.
  Future<void> restoreForUser(String userId) {
    return _runSafely(() async {
      if (!_isCurrentUser(userId)) {
        return;
      }

      final events = await EventSyncService().getOfflineEvents(userId);

      if (!_isCurrentUser(userId)) {
        return;
      }

      final validEvents = events
          .where(
            (event) =>
                event.userId == userId &&
                event.reminderTime != null &&
                event.reminderTime!.isAfter(DateTime.now()),
          )
          .toList();

      // Synchronize the SQLite reminder cache.
      await _reconcileReminderCache(userId, validEvents);

      if (!_isCurrentUser(userId)) {
        return;
      }

      final validPayloads = validEvents.map(_payload).toSet();

      final pending = await _plugin.pendingNotificationRequests();

      final existingPayloads = <String>{};

      // Remove obsolete and duplicate reminders.
      for (final item in pending) {
        if (!_isCurrentUser(userId)) {
          return;
        }

        final payload = item.payload;

        if (payload == null ||
            !validPayloads.contains(payload) ||
            existingPayloads.contains(payload)) {
          await _plugin.cancel(item.id);
        } else {
          existingPayloads.add(payload);
        }
      }

      // Restore missing reminders.
      for (final event in validEvents) {
        if (!_isCurrentUser(userId)) {
          return;
        }

        if (!existingPayloads.contains(_payload(event))) {
          final remaining = await _plugin.pendingNotificationRequests();

          await _schedule(event, _allocateId(remaining));
        }
      }

      debugPrint('[Notification] Reminders restored.');
    });
  }

  // Cancel all reminders during logout.
  Future<void> cancelAll() {
    return _runSafely(() async {
      await _plugin.cancelAll();

      debugPrint('[Notification] All reminders cancelled.');
    });
  }
}
