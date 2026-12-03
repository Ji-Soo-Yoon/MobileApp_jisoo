import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'models.dart';
import 'services.dart';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();

  factory NotificationService() => _instance;

  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  final FirebaseAuth _auth = FirebaseAuth.instance;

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
        _auth.currentUser?.uid != event.userId) {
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

    if (_auth.currentUser?.uid != event.userId) {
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
      if (_auth.currentUser?.uid != event.userId) {
        return;
      }

      final pending = await _plugin.pendingNotificationRequests();

      final matching = pending.where(
        (item) => _matchesEvent(item, event.userId, event.eventId),
      );

      for (final item in matching) {
        await _plugin.cancel(item.id);
      }

      final remaining = await _plugin.pendingNotificationRequests();

      await _schedule(event, _allocateId(remaining));
    });
  }

  // Cancel an individual event reminder.
  Future<void> cancelEvent(String userId, String eventId) {
    return _runSafely(() async {
      final pending = await _plugin.pendingNotificationRequests();

      for (final item in pending) {
        if (_matchesEvent(item, userId, eventId)) {
          await _plugin.cancel(item.id);
        }
      }

      debugPrint('[Notification] Cancelled event: $eventId');
    });
  }

  // Reconcile scheduled reminders with locally stored events.
  Future<void> restoreForUser(String userId) {
    return _runSafely(() async {
      if (_auth.currentUser?.uid != userId) {
        return;
      }

      final events = await EventSyncService().getOfflineEvents(userId);

      if (_auth.currentUser?.uid != userId) {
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

      final validPayloads = validEvents.map(_payload).toSet();

      final pending = await _plugin.pendingNotificationRequests();

      final existingPayloads = <String>{};

      // Remove obsolete and duplicate reminders.
      for (final item in pending) {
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
        if (_auth.currentUser?.uid != userId) {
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
