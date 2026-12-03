import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'models.dart';
import 'services.dart';
import 'notification_service.dart';

// Firebase authentication state provider.
final eventAuthProvider = StreamProvider<User?>((ref) {
  return FirebaseAuth.instance.authStateChanges();
});

// Current authenticated user ID provider.
final eventUserIdProvider = Provider<String?>((ref) {
  return ref.watch(eventAuthProvider).valueOrNull?.uid;
});

// Event repository provider.
final eventRepositoryProvider = Provider<EventRepository>((ref) {
  return EventRepository();
});

// Event repository.
class EventRepository {
  final EventSyncService _sync = EventSyncService();
  final FirebaseAuth _auth = FirebaseAuth.instance;

  final NotificationService _notifications = NotificationService();

  // Get the authenticated user ID.
  String get currentUserId {
    final user = _auth.currentUser;

    if (user == null) {
      throw StateError('User is not authenticated.');
    }

    return user.uid;
  }

  // Create an event and schedule its reminder.
  Future<int> createEvent(Event event) async {
    if (event.userId != currentUserId) {
      throw StateError('Unauthorized event creation.');
    }

    try {
      return await _sync.createEvent(event);
    } finally {
      await _notifications.restoreForUser(event.userId);
    }
  }

  // Read all events.
  Future<List<Event>> getEvents() async {
    final userId = currentUserId;

    final events = await _sync.getEvents(userId);

    await _notifications.restoreForUser(userId);

    return events;
  }

  // Read a specific event.
  Future<Event?> getEventById(String eventId) async {
    return await _sync.getEventById(eventId, currentUserId);
  }

  // Update an event and reconcile its reminder.
  Future<int> updateEvent(Event event) async {
    final userId = currentUserId;

    if (event.userId != userId) {
      throw StateError('Unauthorized event update.');
    }

    try {
      return await _sync.updateEvent(event, userId);
    } finally {
      await _notifications.restoreForUser(userId);
    }
  }

  // Delete an event and remove its reminder.
  Future<int> deleteEvent(String eventId) async {
    final userId = currentUserId;

    try {
      return await _sync.deleteEvent(eventId, userId);
    } finally {
      await _notifications.restoreForUser(userId);
    }
  }

  // Read locally stored events.
  Future<List<Event>> getOfflineEvents() async {
    return await _sync.getOfflineEvents(currentUserId);
  }

  // Read a locally stored event.
  Future<Event?> getOfflineEventById(String eventId) async {
    return await _sync.getOfflineEventById(eventId, currentUserId);
  }

  // Get pending synchronization operations.
  Future<List<Map<String, dynamic>>> getPendingOperations() async {
    return await _sync.getPendingOperations(currentUserId);
  }

  // Retry pending synchronization operations.
  Future<int> retryPendingOperations() async {
    final userId = currentUserId;

    try {
      return await _sync.retryPendingOperations(userId);
    } finally {
      await _notifications.restoreForUser(userId);
    }
  }
}

// Automatic synchronization completion provider.
final eventSyncCompletedProvider = StreamProvider.autoDispose<String>((ref) {
  return EventAutoSyncService().syncCompleted;
});

// Event list state provider.
final eventListProvider = AsyncNotifierProvider<EventListNotifier, List<Event>>(
  EventListNotifier.new,
);

// Individual event provider.
final eventDetailProvider = FutureProvider.autoDispose.family<Event?, String>((
  ref,
  eventId,
) async {
  final userId = ref.watch(eventUserIdProvider);

  if (userId == null) {
    return null;
  }

  final repository = ref.watch(eventRepositoryProvider);

  // Refresh individual event data when the list changes.
  ref.watch(eventListProvider);

  return await repository.getEventById(eventId);
});

// Pending synchronization provider.
final eventPendingProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
      final userId = ref.watch(eventUserIdProvider);

      if (userId == null) {
        return [];
      }

      ref.watch(eventListProvider);

      final repository = ref.watch(eventRepositoryProvider);

      return await repository.getPendingOperations();
    });

// Event list state management.
class EventListNotifier extends AsyncNotifier<List<Event>> {
  EventRepository get _repository => ref.read(eventRepositoryProvider);

  // Initialize event list and watch authentication changes.
  @override
  Future<List<Event>> build() async {
    final userId = ref.watch(eventUserIdProvider);

    if (userId == null) {
      return [];
    }

    // Refresh event data after automatic synchronization.
    ref.listen<AsyncValue<String>>(eventSyncCompletedProvider, (
      previous,
      next,
    ) {
      next.whenData((syncedUserId) {
        if (syncedUserId == userId &&
            FirebaseAuth.instance.currentUser?.uid == userId) {
          ref.invalidateSelf();
        }
      });
    });

    return await _repository.getEvents();
  }

  // Refresh the event list.
  Future<void> refreshEvents() async {
    final userId = ref.read(eventUserIdProvider);

    if (userId == null) {
      state = const AsyncData([]);
      return;
    }

    state = const AsyncLoading();

    final result = await AsyncValue.guard(() => _repository.getEvents());

    if (ref.read(eventUserIdProvider) == userId) {
      state = result;
    }
  }

  // Execute a mutation and refresh event state.
  Future<void> _mutate(Future<void> Function() operation) async {
    final userId = ref.read(eventUserIdProvider);

    if (userId == null) {
      throw StateError('User is not authenticated.');
    }

    state = const AsyncLoading();

    try {
      await operation();

      final events = await _repository.getEvents();

      if (ref.read(eventUserIdProvider) == userId) {
        state = AsyncData(events);
      }
    } catch (error, stackTrace) {
      if (ref.read(eventUserIdProvider) == userId) {
        state = AsyncError(error, stackTrace);
      }

      rethrow;
    }
  }

  // Create an event and refresh the list.
  Future<void> createEvent(Event event) async {
    await _mutate(() async {
      await _repository.createEvent(event);
    });
  }

  // Update an event and refresh the list.
  Future<void> updateEvent(Event event) async {
    await _mutate(() async {
      await _repository.updateEvent(event);
    });
  }

  // Delete an event and refresh the list.
  Future<void> deleteEvent(String eventId) async {
    await _mutate(() async {
      await _repository.deleteEvent(eventId);
    });
  }

  // Retry synchronization and refresh the list.
  Future<void> retrySynchronization() async {
    await _mutate(() async {
      await _repository.retryPendingOperations();
    });
  }
}
