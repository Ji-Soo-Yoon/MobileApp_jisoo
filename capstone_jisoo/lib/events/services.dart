import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';

import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:cloud_firestore/cloud_firestore.dart' hide Transaction;
import 'package:firebase_auth/firebase_auth.dart';

import 'models.dart';

// SQLite database management
class EventDatabase {
  static final EventDatabase _instance = EventDatabase._internal();

  factory EventDatabase() => _instance;

  EventDatabase._internal();

  static Database? _database;

  static const String databaseName = 'events.db';
  static const String tableName = 'events';
  static const String pendingSyncTableName = 'pending_sync';
  static const int databaseVersion = 2;

  // Database getter
  Future<Database> get database async {
    if (_database != null) {
      return _database!;
    }

    _database = await _initializeDatabase();

    return _database!;
  }

  // Initialize SQLite database
  Future<Database> _initializeDatabase() async {
    final databasePath = await getDatabasesPath();
    final path = join(databasePath, databaseName);

    return await openDatabase(
      path,
      version: databaseVersion,
      onCreate: _createDatabase,
      onUpgrade: _upgradeDatabase,
    );
  }

  // Create database tables
  Future<void> _createDatabase(Database db, int version) async {
    await db.execute('''
      CREATE TABLE $tableName (
        eventId TEXT PRIMARY KEY NOT NULL,
        title TEXT NOT NULL,
        type TEXT NOT NULL,
        location TEXT NOT NULL,
        timeInfo TEXT NOT NULL,
        userId TEXT NOT NULL,
        reminderTime TEXT
      )
    ''');

    await _createPendingSyncTable(db);
  }

  // Upgrade existing database
  Future<void> _upgradeDatabase(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2 && newVersion >= 2) {
      await _createPendingSyncTable(db);
    }
  }

  // Create pending synchronization table
  Future<void> _createPendingSyncTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $pendingSyncTableName (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        eventId TEXT NOT NULL,
        userId TEXT NOT NULL,
        operation TEXT NOT NULL
          CHECK(operation IN ('create', 'update', 'delete')),
        eventData TEXT,
        createdAt TEXT NOT NULL,
        retryCount INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_pending_sync_user
      ON $pendingSyncTableName (userId, id)
    ''');
  }
}

// SQLite CRUD service
class EventService {
  final EventDatabase _eventDatabase = EventDatabase();

  // Create: Insert a new event
  Future<int> insertEvent(Event event) async {
    final db = await _eventDatabase.database;

    return await db.insert(
      EventDatabase.tableName,
      event.toMap(),
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
  }

  // Read: Get all events belonging to a user
  Future<List<Event>> getEvents(String userId) async {
    final db = await _eventDatabase.database;

    final List<Map<String, dynamic>> maps = await db.query(
      EventDatabase.tableName,
      where: 'userId = ?',
      whereArgs: [userId],
      orderBy: 'timeInfo ASC',
    );

    return maps.map((map) => Event.fromMap(map)).toList();
  }

  // Read: Get a specific event
  Future<Event?> getEventById(String eventId, String userId) async {
    final db = await _eventDatabase.database;

    final List<Map<String, dynamic>> maps = await db.query(
      EventDatabase.tableName,
      where: 'eventId = ? AND userId = ?',
      whereArgs: [eventId, userId],
      limit: 1,
    );

    if (maps.isEmpty) {
      return null;
    }

    return Event.fromMap(maps.first);
  }

  // Update: Update an existing event
  Future<int> updateEvent(Event event, String userId) async {
    if (event.userId != userId) {
      return 0;
    }

    final db = await _eventDatabase.database;

    final values = event.toMap();

    values.remove('eventId');
    values.remove('userId');

    return await db.update(
      EventDatabase.tableName,
      values,
      where: 'eventId = ? AND userId = ?',
      whereArgs: [event.eventId, userId],
    );
  }

  // Delete: Delete an existing event
  Future<int> deleteEvent(String eventId, String userId) async {
    final db = await _eventDatabase.database;

    return await db.delete(
      EventDatabase.tableName,
      where: 'eventId = ? AND userId = ?',
      whereArgs: [eventId, userId],
    );
  }
}

// Firestore CRUD service
class FirestoreEventService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  final FirebaseAuth _auth = FirebaseAuth.instance;

  // Verify the authenticated user
  void _verifyUser(String userId) {
    final currentUser = _auth.currentUser;

    if (currentUser == null) {
      throw StateError('User is not authenticated.');
    }

    if (currentUser.uid != userId) {
      throw StateError('Unauthorized user access.');
    }
  }

  // Get the events collection for a specific user
  CollectionReference<Map<String, dynamic>> _eventsCollection(String userId) {
    _verifyUser(userId);

    return _firestore.collection('users').doc(userId).collection('events');
  }

  // Get a specific event document
  DocumentReference<Map<String, dynamic>> _eventDocument(
    String userId,
    String eventId,
  ) {
    return _eventsCollection(userId).doc(eventId);
  }

  // Create: Insert a new event into Firestore
  Future<void> insertEvent(Event event) async {
    final document = _eventDocument(event.userId, event.eventId);

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(document);

      if (snapshot.exists) {
        throw StateError('Event already exists.');
      }

      transaction.set(document, event.toFirestore());
    });
  }

  // Read: Get all events belonging to a user
  Future<List<Event>> getEvents(String userId) async {
    final snapshot = await _eventsCollection(userId)
        .orderBy('timeInfo', descending: false)
        .get(const GetOptions(source: Source.server));

    _verifyUser(userId);

    return snapshot.docs.map((doc) {
      final event = Event.fromFirestore(doc.data());

      if (event.userId != userId || event.eventId != doc.id) {
        throw StateError('Invalid remote event ownership.');
      }

      return event;
    }).toList();
  }

  // Read: Get a specific event from Firestore
  Future<Event?> getEventById(String eventId, String userId) async {
    final snapshot = await _eventDocument(
      userId,
      eventId,
    ).get(const GetOptions(source: Source.server));

    _verifyUser(userId);

    final data = snapshot.data();

    if (!snapshot.exists || data == null) {
      return null;
    }

    final event = Event.fromFirestore(data);

    if (event.userId != userId || event.eventId != eventId) {
      throw StateError('Invalid remote event ownership.');
    }

    return event;
  }

  // Update: Update an existing event in Firestore
  Future<void> updateEvent(Event event, String userId) async {
    _verifyUser(userId);

    if (event.userId != userId) {
      throw StateError('Unauthorized event update.');
    }

    final document = _eventDocument(userId, event.eventId);

    final values = event.toFirestore();

    values.remove('eventId');
    values.remove('userId');

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(document);

      if (!snapshot.exists) {
        throw StateError('Event does not exist.');
      }

      final data = snapshot.data();

      if (data == null || data['userId'] != userId) {
        throw StateError('Unauthorized event update.');
      }

      transaction.update(document, values);
    });
  }

  // Delete: Delete an existing event from Firestore
  Future<void> deleteEvent(String eventId, String userId) async {
    final document = _eventDocument(userId, eventId);

    await _firestore.runTransaction((transaction) async {
      _verifyUser(userId);
      final snapshot = await transaction.get(document);
      _verifyUser(userId);

      if (!snapshot.exists) {
        return;
      }

      final data = snapshot.data();

      if (data == null ||
          data['userId'] != userId ||
          data['eventId'] != eventId) {
        throw StateError('Unauthorized event deletion.');
      }

      transaction.delete(document);
    });
  }

  // Send a pending create or update operation
  Future<void> sendEvent(Event event, String operation) async {
    _verifyUser(event.userId);

    if (operation != 'create' && operation != 'update') {
      throw ArgumentError('Invalid synchronization operation.');
    }

    final document = _eventDocument(event.userId, event.eventId);

    await _firestore.runTransaction((transaction) async {
      _verifyUser(event.userId);

      final snapshot = await transaction.get(document);

      _verifyUser(event.userId);

      if (snapshot.exists) {
        final data = snapshot.data();

        if (data == null ||
            data['userId'] != event.userId ||
            data['eventId'] != event.eventId) {
          throw StateError('Invalid event ownership.');
        }

        final existingEvent = Event.fromFirestore(data);

        if (jsonEncode(existingEvent.toMap()) == jsonEncode(event.toMap())) {
          return;
        }

        if (operation == 'create') {
          throw StateError('Event creation conflict.');
        }

        final values = event.toFirestore();

        values.remove('eventId');
        values.remove('userId');

        transaction.update(document, values);
      } else {
        if (operation == 'update') {
          throw StateError('Remote event does not exist.');
        }

        transaction.set(document, event.toFirestore());
      }
    });
  }
}

// SQLite and Firestore synchronization service
class EventSyncService {
  static final EventSyncService _instance = EventSyncService._internal();

  factory EventSyncService() => _instance;

  EventSyncService._internal();

  final FirebaseAuth _auth = FirebaseAuth.instance;

  final EventDatabase _eventDatabase = EventDatabase();

  final EventService _localService = EventService();

  final FirestoreEventService _firestoreService = FirestoreEventService();

  // Synchronization state
  bool _isSyncing = false;

  bool _isRefreshing = false;

  bool get isSyncing => _isSyncing;

  bool get isRefreshing => _isRefreshing;

  // Get the authenticated user's ID
  String get currentUserId {
    final currentUser = _auth.currentUser;

    if (currentUser == null) {
      throw StateError('User is not authenticated.');
    }

    return currentUser.uid;
  }

  // Verify user ownership
  void verifyUser(String userId) {
    if (currentUserId != userId) {
      throw StateError('Unauthorized user access.');
    }
  }

  // Verify event ownership
  void verifyEventOwner(Event event) {
    verifyUser(event.userId);
  }

  // Add an operation to the synchronization queue
  Future<int> _addPendingOperation(
    Transaction transaction, {
    required String eventId,
    required String userId,
    required String operation,
    Event? event,
  }) async {
    verifyUser(userId);

    return await transaction.insert(EventDatabase.pendingSyncTableName, {
      'eventId': eventId,
      'userId': userId,
      'operation': operation,
      'eventData': event == null ? null : jsonEncode(event.toMap()),
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'retryCount': 0,
    });
  }

  // Create an event locally before synchronization
  Future<int> createLocalEvent(Event event) async {
    verifyEventOwner(event);

    final db = await _eventDatabase.database;

    return await db.transaction((transaction) async {
      verifyEventOwner(event);

      final pending = await transaction.query(
        EventDatabase.pendingSyncTableName,
        where: 'eventId = ? AND userId = ?',
        whereArgs: [event.eventId, event.userId],
        limit: 1,
      );
      if (pending.isNotEmpty) {
        throw StateError('Event ID has pending operations.');
      }

      final result = await transaction.insert(
        EventDatabase.tableName,
        event.toMap(),
        conflictAlgorithm: ConflictAlgorithm.abort,
      );

      await _addPendingOperation(
        transaction,
        eventId: event.eventId,
        userId: event.userId,
        operation: 'create',
        event: event,
      );

      return result;
    });
  }

  // Update an event locally before synchronization
  Future<int> updateLocalEvent(Event event, String userId) async {
    verifyUser(userId);
    if (event.userId != userId) {
      throw StateError('Unauthorized event update.');
    }

    final db = await _eventDatabase.database;

    return await db.transaction((transaction) async {
      verifyUser(userId);

      final values = event.toMap();

      values.remove('eventId');
      values.remove('userId');

      final result = await transaction.update(
        EventDatabase.tableName,
        values,
        where: 'eventId = ? AND userId = ?',
        whereArgs: [event.eventId, userId],
      );

      if (result > 0) {
        await _addPendingOperation(
          transaction,
          eventId: event.eventId,
          userId: userId,
          operation: 'update',
          event: event,
        );
      }

      return result;
    });
  }

  // Delete an event locally before synchronization
  Future<int> deleteLocalEvent(String eventId, String userId) async {
    verifyUser(userId);

    final db = await _eventDatabase.database;

    return await db.transaction((transaction) async {
      verifyUser(userId);

      final result = await transaction.delete(
        EventDatabase.tableName,
        where: 'eventId = ? AND userId = ?',
        whereArgs: [eventId, userId],
      );

      if (result > 0) {
        await _addPendingOperation(
          transaction,
          eventId: eventId,
          userId: userId,
          operation: 'delete',
        );
      }

      return result;
    });
  }

  // Get pending operations for the authenticated user
  Future<List<Map<String, dynamic>>> getPendingOperations(String userId) async {
    verifyUser(userId);

    final db = await _eventDatabase.database;

    verifyUser(userId);

    return await db.query(
      EventDatabase.pendingSyncTableName,
      where: 'userId = ?',
      whereArgs: [userId],
      orderBy: 'id ASC',
    );
  }

  // Send a single pending operation to Firestore
  Future<void> _sendPendingOperation(
    Map<String, dynamic> pendingOperation,
    String userId,
  ) async {
    verifyUser(userId);

    final eventId = pendingOperation['eventId'] as String;
    final ownerId = pendingOperation['userId'] as String;
    final operation = pendingOperation['operation'] as String;

    if (ownerId != userId) {
      throw StateError('Unauthorized pending operation.');
    }

    switch (operation) {
      case 'create':
      case 'update':
        final eventData = pendingOperation['eventData'];

        if (eventData is! String) {
          throw StateError('Missing event data.');
        }

        final decoded = jsonDecode(eventData);

        if (decoded is! Map<String, dynamic>) {
          throw StateError('Invalid event data.');
        }

        final event = Event.fromMap(decoded);

        verifyEventOwner(event);

        if (event.eventId != eventId) {
          throw StateError('Event ID mismatch.');
        }

        await _firestoreService.sendEvent(event, operation);

        break;

      case 'delete':
        await _firestoreService.deleteEvent(eventId, userId);

        break;

      default:
        throw StateError('Invalid synchronization operation.');
    }
  }

  // Remove an operation after successful transmission
  Future<void> _removePendingOperation(int operationId, String userId) async {
    verifyUser(userId);

    final db = await _eventDatabase.database;

    verifyUser(userId);

    await db.delete(
      EventDatabase.pendingSyncTableName,
      where: 'id = ? AND userId = ?',
      whereArgs: [operationId, userId],
    );
  }

  Future<int> syncPendingOperations(String userId) async {
    verifyUser(userId);

    if (_isSyncing || _isRefreshing) {
      return 0;
    }

    _isSyncing = true;

    int syncedCount = 0;

    try {
      while (true) {
        final pendingOperations = await getPendingOperations(userId);

        if (pendingOperations.isEmpty) {
          break;
        }

        final operation = pendingOperations.first;

        verifyUser(userId);

        final operationId = operation['id'] as int;
        final eventId = operation['eventId'] as String;

        try {
          // Verify server availability before transmission
          await _firestoreService.getEventById(eventId, userId);

          verifyUser(userId);

          // Send the pending operation to Firestore
          await _sendPendingOperation(operation, userId);

          // Remove only after successful transmission
          await _removePendingOperation(operationId, userId);
        } catch (_) {
          // Preserve the pending operation and increase retryCount
          await _recordSyncFailure(operationId, userId);

          rethrow;
        }

        syncedCount++;
      }

      return syncedCount;
    } finally {
      _isSyncing = false;
    }
  }

  // Save a remote event without overwriting another user
  Future<void> _saveRemoteEvent(
    Transaction transaction,
    Event event,
    String userId,
  ) async {
    verifyUser(userId);

    if (event.userId != userId) {
      throw StateError('Unauthorized remote event.');
    }

    final existing = await transaction.query(
      EventDatabase.tableName,
      where: 'eventId = ?',
      whereArgs: [event.eventId],
      limit: 1,
    );

    if (existing.isEmpty) {
      await transaction.insert(
        EventDatabase.tableName,
        event.toMap(),
        conflictAlgorithm: ConflictAlgorithm.abort,
      );
    } else {
      if (existing.first['userId'] != userId) {
        throw StateError('Local event ID ownership conflict.');
      }

      final values = event.toMap();

      values.remove('eventId');
      values.remove('userId');

      await transaction.update(
        EventDatabase.tableName,
        values,
        where: 'eventId = ? AND userId = ?',
        whereArgs: [event.eventId, userId],
      );
    }
  }

  // Get all event IDs with pending local changes
  Future<Set<String>> _getPendingEventIds(
    Transaction transaction,
    String userId,
  ) async {
    verifyUser(userId);

    final pending = await transaction.query(
      EventDatabase.pendingSyncTableName,
      columns: ['eventId'],
      where: 'userId = ?',
      whereArgs: [userId],
    );

    return pending.map((operation) => operation['eventId'] as String).toSet();
  }

  // Online-first read: Get all events from Firestore
  Future<List<Event>> getOnlineEvents(String userId) async {
    verifyUser(userId);

    if (_isSyncing || _isRefreshing) {
      throw StateError('Synchronization is already in progress.');
    }

    _isRefreshing = true;

    try {
      final remoteEvents = await _firestoreService.getEvents(userId);

      verifyUser(userId);

      final db = await _eventDatabase.database;

      return await db.transaction((transaction) async {
        verifyUser(userId);

        final pendingEventIds = await _getPendingEventIds(transaction, userId);

        final remoteEventIds = remoteEvents
            .map((event) => event.eventId)
            .toSet();

        for (final event in remoteEvents) {
          if (pendingEventIds.contains(event.eventId)) {
            continue;
          }

          await _saveRemoteEvent(transaction, event, userId);
        }

        final localEvents = await transaction.query(
          EventDatabase.tableName,
          where: 'userId = ?',
          whereArgs: [userId],
        );

        for (final localEvent in localEvents) {
          final eventId = localEvent['eventId'] as String;

          if (!remoteEventIds.contains(eventId) &&
              !pendingEventIds.contains(eventId)) {
            await transaction.delete(
              EventDatabase.tableName,
              where: 'eventId = ? AND userId = ?',
              whereArgs: [eventId, userId],
            );
          }
        }

        final result = await transaction.query(
          EventDatabase.tableName,
          where: 'userId = ?',
          whereArgs: [userId],
          orderBy: 'timeInfo ASC',
        );

        verifyUser(userId);

        return result.map((map) => Event.fromMap(map)).toList();
      });
    } finally {
      _isRefreshing = false;
    }
  }

  // Online-first read: Get a specific event
  Future<Event?> getOnlineEventById(String eventId, String userId) async {
    verifyUser(userId);

    if (_isSyncing || _isRefreshing) {
      throw StateError('Synchronization is already in progress.');
    }

    _isRefreshing = true;

    try {
      final remoteEvent = await _firestoreService.getEventById(eventId, userId);

      verifyUser(userId);

      final db = await _eventDatabase.database;

      return await db.transaction((transaction) async {
        verifyUser(userId);

        final pendingEventIds = await _getPendingEventIds(transaction, userId);

        if (!pendingEventIds.contains(eventId)) {
          if (remoteEvent == null) {
            await transaction.delete(
              EventDatabase.tableName,
              where: 'eventId = ? AND userId = ?',
              whereArgs: [eventId, userId],
            );
          } else {
            await _saveRemoteEvent(transaction, remoteEvent, userId);
          }
        }

        final result = await transaction.query(
          EventDatabase.tableName,
          where: 'eventId = ? AND userId = ?',
          whereArgs: [eventId, userId],
          limit: 1,
        );

        verifyUser(userId);

        if (result.isEmpty) {
          return null;
        }

        return Event.fromMap(result.first);
      });
    } finally {
      _isRefreshing = false;
    }
  }

  // Step 5-6: Offline SQLite read

  // Identify temporary Firestore connectivity errors
  bool _isNetworkError(FirebaseException error) {
    return error.plugin == 'cloud_firestore' &&
        (error.code == 'unavailable' || error.code == 'deadline-exceeded');
  }

  // Offline read: Get all events from SQLite
  Future<List<Event>> getOfflineEvents(String userId) async {
    verifyUser(userId);

    final events = await _localService.getEvents(userId);

    verifyUser(userId);

    return events;
  }

  // Offline read: Get a specific event from SQLite
  Future<Event?> getOfflineEventById(String eventId, String userId) async {
    verifyUser(userId);

    final event = await _localService.getEventById(eventId, userId);

    verifyUser(userId);

    return event;
  }

  // Unified read: Firestore first, SQLite fallback
  Future<List<Event>> getEvents(String userId) async {
    verifyUser(userId);

    // Use local data while synchronization is in progress
    if (_isSyncing || _isRefreshing) {
      return await getOfflineEvents(userId);
    }

    try {
      return await getOnlineEvents(userId);
    } on FirebaseException catch (error) {
      verifyUser(userId);

      // Do not hide permission or authentication errors
      if (!_isNetworkError(error)) {
        rethrow;
      }

      return await getOfflineEvents(userId);
    }
  }

  // Unified read: Get a specific event
  Future<Event?> getEventById(String eventId, String userId) async {
    verifyUser(userId);

    if (_isSyncing || _isRefreshing) {
      return await getOfflineEventById(eventId, userId);
    }

    try {
      return await getOnlineEventById(eventId, userId);
    } on FirebaseException catch (error) {
      verifyUser(userId);

      if (!_isNetworkError(error)) {
        rethrow;
      }

      return await getOfflineEventById(eventId, userId);
    }
  }

  // Record a failed attempt without removing the queued operation.
  Future<void> _recordSyncFailure(int operationId, String userId) async {
    verifyUser(userId);
    final db = await _eventDatabase.database;
    verifyUser(userId);
    await db.rawUpdate(
      'UPDATE ${EventDatabase.pendingSyncTableName} '
      'SET retryCount = retryCount + 1 WHERE id = ? AND userId = ?',
      [operationId, userId],
    );
  }

  // Retry the durable queue in its original order.
  Future<int> retryPendingOperations(String userId) async {
    verifyUser(userId);
    return await syncPendingOperations(userId);
  }

  // Temporary network errors leave the local write and queue intact.
  Future<void> _trySync(String userId) async {
    verifyUser(userId);
    try {
      await syncPendingOperations(userId);
    } on FirebaseException catch (error) {
      verifyUser(userId);
      if (!_isNetworkError(error)) {
        rethrow;
      }
    }
    verifyUser(userId);
  }

  // Create: commit locally, then attempt remote synchronization.
  Future<int> createEvent(Event event) async {
    verifyEventOwner(event);
    final result = await createLocalEvent(event);
    await _trySync(event.userId);
    return result;
  }

  // Update: commit locally, then attempt remote synchronization.
  Future<int> updateEvent(Event event, String userId) async {
    verifyUser(userId);
    verifyEventOwner(event);
    final result = await updateLocalEvent(event, userId);
    if (result > 0) {
      await _trySync(userId);
    }
    return result;
  }

  // Delete: commit locally, then attempt remote synchronization.
  Future<int> deleteEvent(String eventId, String userId) async {
    verifyUser(userId);
    final result = await deleteLocalEvent(eventId, userId);
    if (result > 0) {
      await _trySync(userId);
    }
    return result;
  }
}

// Step 5-7: Automatic synchronization while the app is running.
class EventAutoSyncService {
  static final EventAutoSyncService _instance =
      EventAutoSyncService._internal();
  factory EventAutoSyncService() => _instance;
  EventAutoSyncService._internal();

  final Connectivity _connectivity = Connectivity();
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final EventSyncService _sync = EventSyncService();

  StreamSubscription<List<ConnectivityResult>>? _subscription;
  Timer? _retryTimer;
  Future<void>? _activeRun;
  String? _userId;
  int _generation = 0;
  Object? lastError;

  // Step 6: Notify Riverpod after automatic synchronization.
  final StreamController<String> _syncCompletedController =
      StreamController<String>.broadcast();

  Stream<String> get syncCompleted => _syncCompletedController.stream;

  bool get isRunning => _userId != null;
  bool get isAutoSyncing => _activeRun != null;

  bool _isCurrent(String userId, int generation) =>
      _generation == generation &&
      _userId == userId &&
      _auth.currentUser?.uid == userId;

  Future<void> startAutoSync(String userId) async {
    _sync.verifyUser(userId);
    if (_userId == userId) return;
    await stopAutoSync();
    _sync.verifyUser(userId);
    _userId = userId;
    final generation = ++_generation;
    lastError = null;

    _subscription = _connectivity.onConnectivityChanged.listen(
      (results) {
        if (_isCurrent(userId, generation) &&
            results.any((result) => result != ConnectivityResult.none)) {
          unawaited(_requestSync(userId, generation));
        }
      },
      onError: (Object error) {
        if (_isCurrent(userId, generation)) lastError = error;
      },
    );

    _retryTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      unawaited(_requestSync(userId, generation));
    });

    unawaited(_requestSync(userId, generation));
  }

  Future<void> _requestSync(String userId, int generation) async {
    if (!_isCurrent(userId, generation) || _activeRun != null) return;
    final run = _runSync(userId, generation);
    _activeRun = run;
    try {
      await run;
    } finally {
      if (identical(_activeRun, run)) _activeRun = null;
    }
  }

  Future<void> _runSync(String userId, int generation) async {
    try {
      final results = await _connectivity.checkConnectivity();

      if (!_isCurrent(userId, generation)) return;

      if (!results.any((result) => result != ConnectivityResult.none)) {
        return;
      }

      if (_sync.isSyncing || _sync.isRefreshing) return;

      final syncedCount = await _sync.retryPendingOperations(userId);

      if (_isCurrent(userId, generation)) {
        lastError = null;

        if (syncedCount > 0) {
          _syncCompletedController.add(userId);
        }
      }
    } catch (error) {
      if (_isCurrent(userId, generation)) {
        lastError = error;
      }
    }
  }

  Future<void> stopAutoSync() async {
    ++_generation;
    _userId = null;
    _retryTimer?.cancel();
    _retryTimer = null;
    final subscription = _subscription;
    _subscription = null;
    await subscription?.cancel();
    final activeRun = _activeRun;
    if (activeRun != null) await activeRun;
  }
}
