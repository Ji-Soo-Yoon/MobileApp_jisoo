import 'dart:convert';

import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as path;
import 'package:firebase_auth/firebase_auth.dart';

class LocalStorage {
  // Singleton instance.
  static final LocalStorage _instance = LocalStorage._internal();

  factory LocalStorage() => _instance;

  LocalStorage._internal();

  static const String databaseName = 'local_storage.db';

  static const int databaseVersion = 1;

  static const String settingsTable = 'system_settings';

  static const String draftsTable = 'draft_data';

  static const String remindersTable = 'reminder_cache';

  Future<Database>? _databaseFuture;

  // Serialize SQLite operations.
  Future<void> _operationQueue = Future<void>.value();

  // Track session cleanup.
  bool _sessionClosing = false;

  int _sessionGeneration = 0;

  bool get isSessionClosing => _sessionClosing;

  // Block new operations during logout.
  void beginSessionCleanup() {
    _sessionClosing = true;
    _sessionGeneration++;
  }

  // Release the session cleanup lock.
  void endSessionCleanup() {
    _sessionGeneration++;
    _sessionClosing = false;
  }

  // Initialize the local database.
  Future<Database> get database {
    return _databaseFuture ??= _initializeDatabase();
  }

  Future<Database> _initializeDatabase() async {
    try {
      final databasePath = await getDatabasesPath();

      return await openDatabase(
        path.join(databasePath, databaseName),

        version: databaseVersion,

        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE $settingsTable (
              userId TEXT NOT NULL,
              settingKey TEXT NOT NULL,
              settingValue TEXT NOT NULL,
              updatedAt TEXT NOT NULL,
              PRIMARY KEY (userId, settingKey)
            )
          ''');

          await db.execute('''
            CREATE TABLE $draftsTable (
              userId TEXT NOT NULL,
              draftKey TEXT NOT NULL,
              draftData TEXT NOT NULL,
              updatedAt TEXT NOT NULL,
              PRIMARY KEY (userId, draftKey)
            )
          ''');

          await db.execute('''
            CREATE TABLE $remindersTable (
              userId TEXT NOT NULL,
              eventId TEXT NOT NULL,
              title TEXT NOT NULL,
              reminderTime TEXT NOT NULL,
              updatedAt TEXT NOT NULL,
              PRIMARY KEY (userId, eventId)
            )
          ''');
        },
      );
    } catch (error) {
      _databaseFuture = null;
      rethrow;
    }
  }

  // Get the authenticated user's ID.
  String _requireUserId() {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw StateError('No user logged in');
    }

    return user.uid;
  }

  // Verify the authenticated user.
  void _verifyUser(String userId) {
    if (FirebaseAuth.instance.currentUser?.uid != userId) {
      throw StateError('User session has changed');
    }
  }

  // Verify that the session is still active.
  void _verifySession(String userId, int generation) {
    _verifyUser(userId);

    if (_sessionClosing || generation != _sessionGeneration) {
      throw StateError('User session is closing');
    }
  }

  String _currentTimestamp() {
    return DateTime.now().toUtc().toIso8601String();
  }

  // Execute SQLite operations sequentially.
  Future<T> _enqueue<T>(Future<T> Function() operation) {
    final result = _operationQueue.then<T>((_) => operation());

    // Keep the queue usable after an operation fails.
    _operationQueue = result.then<void>(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {},
    );

    return result;
  }

  // Execute an operation for the current user session.
  Future<T> _runForUser<T>(
    Future<T> Function(Database db, String userId) operation,
  ) async {
    final userId = _requireUserId();

    final generation = _sessionGeneration;

    _verifySession(userId, generation);

    return _enqueue<T>(() async {
      _verifySession(userId, generation);

      final db = await database;

      _verifySession(userId, generation);

      final result = await operation(db, userId);

      _verifySession(userId, generation);

      return result;
    });
  }

  // ===================================================
  // System Settings
  // ===================================================

  Future<void> saveSetting(String key, Object? value) async {
    final encodedValue = jsonEncode(value);

    await _runForUser<void>((db, userId) async {
      await db.insert(settingsTable, {
        'userId': userId,
        'settingKey': key,
        'settingValue': encodedValue,
        'updatedAt': _currentTimestamp(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  Future<Object?> getSetting(String key) {
    return _runForUser<Object?>((db, userId) async {
      final rows = await db.query(
        settingsTable,
        where: 'userId = ? AND settingKey = ?',
        whereArgs: [userId, key],
        limit: 1,
      );

      if (rows.isEmpty) {
        return null;
      }

      return jsonDecode(rows.first['settingValue'] as String);
    });
  }

  Future<void> deleteSetting(String key) {
    return _runForUser<void>((db, userId) async {
      await db.delete(
        settingsTable,
        where: 'userId = ? AND settingKey = ?',
        whereArgs: [userId, key],
      );
    });
  }

  // ===================================================
  // Draft Data
  // ===================================================

  Future<void> saveDraft(String key, Map<String, dynamic> data) async {
    final encodedData = jsonEncode(data);

    await _runForUser<void>((db, userId) async {
      await db.insert(draftsTable, {
        'userId': userId,
        'draftKey': key,
        'draftData': encodedData,
        'updatedAt': _currentTimestamp(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  Future<Map<String, dynamic>?> getDraft(String key) {
    return _runForUser<Map<String, dynamic>?>((db, userId) async {
      final rows = await db.query(
        draftsTable,
        where: 'userId = ? AND draftKey = ?',
        whereArgs: [userId, key],
        limit: 1,
      );

      if (rows.isEmpty) {
        return null;
      }

      return Map<String, dynamic>.from(
        jsonDecode(rows.first['draftData'] as String) as Map,
      );
    });
  }

  Future<void> deleteDraft(String key) {
    return _runForUser<void>((db, userId) async {
      await db.delete(
        draftsTable,
        where: 'userId = ? AND draftKey = ?',
        whereArgs: [userId, key],
      );
    });
  }

  // ===================================================
  // Reminder Cache
  // ===================================================

  Future<void> cacheReminder({
    required String eventId,
    required String title,
    required DateTime reminderTime,
  }) {
    return _runForUser<void>((db, userId) async {
      await db.insert(remindersTable, {
        'userId': userId,
        'eventId': eventId,
        'title': title,
        'reminderTime': reminderTime.toUtc().toIso8601String(),
        'updatedAt': _currentTimestamp(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  Future<List<Map<String, Object?>>> getCachedReminders() {
    return _runForUser<List<Map<String, Object?>>>((db, userId) async {
      return db.query(
        remindersTable,
        where: 'userId = ?',
        whereArgs: [userId],
        orderBy: 'reminderTime ASC',
      );
    });
  }

  Future<void> deleteCachedReminder(String eventId) {
    return _runForUser<void>((db, userId) async {
      await db.delete(
        remindersTable,
        where: 'userId = ? AND eventId = ?',
        whereArgs: [userId, eventId],
      );
    });
  }

  // ===================================================
  // Temporary Session Cleanup
  // ===================================================

  Future<void> clearTemporarySession() async {
    final userId = _requireUserId();

    // Ensure that new operations cannot enter the queue.
    if (!_sessionClosing) {
      beginSessionCleanup();
    }

    // Wait for previous SQLite operations to finish.
    await _enqueue<void>(() async {
      _verifyUser(userId);

      final db = await database;

      _verifyUser(userId);

      await db.transaction((txn) async {
        _verifyUser(userId);

        // Delete temporary drafts.
        await txn.delete(draftsTable, where: 'userId = ?', whereArgs: [userId]);

        // Delete temporary reminder cache.
        await txn.delete(
          remindersTable,
          where: 'userId = ?',
          whereArgs: [userId],
        );

        _verifyUser(userId);
      });
    });
  }
}
