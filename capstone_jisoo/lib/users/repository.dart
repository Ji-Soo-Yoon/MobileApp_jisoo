import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'services.dart';

import '../core/local_storage.dart';

import '../events/services.dart';
import '../events/notification_service.dart';
import '../events/repository.dart';
import '../maps/repository.dart';

// Authentication repository provider.
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(
    onSessionCleared: () {
      // Clear temporary event-related provider states.
      ref.invalidate(eventListProvider);
      ref.invalidate(eventDetailProvider);
      ref.invalidate(eventPendingProvider);

      // Clear temporary map-related provider states.
      ref.invalidate(mapStateProvider);
      ref.invalidate(mapRepositoryProvider);
    },
  );
});

class AuthRepository {
  final VoidCallback? onSessionCleared;

  AuthRepository({this.onSessionCleared});

  final AuthService _authService = AuthService();

  final FirebaseAuth _auth = FirebaseAuth.instance;

  final EventAutoSyncService _autoSync = EventAutoSyncService();

  final NotificationService _notifications = NotificationService();

  final LocalStorage _localStorage = LocalStorage();

  bool _isLoggingOut = false;

  // Start automatic synchronization.
  Future<void> _startEventAutoSync() async {
    final user = _auth.currentUser;

    if (user == null) {
      debugPrint('[AutoSync] No authenticated user.');
      return;
    }

    try {
      await _autoSync.startAutoSync(user.uid);

      debugPrint('[AutoSync] Started for user: ${user.uid}');
    } catch (error) {
      debugPrint('[AutoSync] Start failed: $error');
    }
  }

  // Request permissions and restore event reminders.
  Future<void> _restoreNotifications() async {
    final user = _auth.currentUser;

    if (user == null) {
      return;
    }

    try {
      await _notifications.requestPermissions();

      await _notifications.restoreForUser(user.uid);
    } catch (error) {
      // Notification failure must not invalidate authentication.
      debugPrint('[Notification] Restore failed: $error');
    }
  }

  // Clear temporary Riverpod session information.
  void _clearTemporarySession() {
    onSessionCleared?.call();

    debugPrint('[Session] Temporary provider states cleared.');
  }

  // Clear temporary SQLite session information.
  Future<void> _clearLocalSession() async {
    if (_auth.currentUser == null) {
      return;
    }

    await _localStorage.clearTemporarySession();

    debugPrint('[LocalStorage] Temporary drafts cleared.');
    debugPrint('[LocalStorage] Temporary reminder cache cleared.');
  }

  // Login and start automatic synchronization.
  Future<void> login(String email, String password) async {
    if (_isLoggingOut || _localStorage.isSessionClosing) {
      throw StateError('Logout is currently in progress.');
    }

    await _autoSync.stopAutoSync();

    try {
      await _authService.login(email, password);
    } catch (error) {
      await _startEventAutoSync();
      rethrow;
    }

    await _startEventAutoSync();

    await _restoreNotifications();
  }

  // Register and start automatic synchronization.
  Future<void> register(String email, String password) async {
    if (_isLoggingOut || _localStorage.isSessionClosing) {
      throw StateError('Logout is currently in progress.');
    }

    await _autoSync.stopAutoSync();

    try {
      await _authService.register(email, password);
    } catch (error) {
      await _startEventAutoSync();
      rethrow;
    }

    await _startEventAutoSync();

    await _restoreNotifications();
  }

  // Stop synchronization and clear the current session.
  Future<void> logout() async {
    // Prevent duplicate logout operations.
    if (_isLoggingOut) {
      throw StateError('Logout is already in progress.');
    }

    _isLoggingOut = true;

    // Block new SQLite operations immediately.
    _localStorage.beginSessionCleanup();

    debugPrint('[Session] Session cleanup started.');

    try {
      // Stop automatic synchronization.
      await _autoSync.stopAutoSync();

      debugPrint('[AutoSync] Stopped before logout.');

      // Cancel scheduled notifications.
      await _notifications.cancelAll();

      // Wait for previous SQLite operations and
      // delete temporary session information.
      await _clearLocalSession();

      // Sign out from Firebase.
      await _authService.logout();

      // Cancel any remaining notification operations.
      await _notifications.cancelAll();

      // Clear temporary Riverpod provider states.
      _clearTemporarySession();

      debugPrint('[Auth] Logout successful.');
    } catch (error) {
      debugPrint('[Auth] Logout failed: $error');

      // Release the session lock before restoring services.
      if (_localStorage.isSessionClosing) {
        _localStorage.endSessionCleanup();
      }

      // Restore services if the user is still authenticated.
      if (_auth.currentUser != null) {
        await _startEventAutoSync();

        await _restoreNotifications();
      } else {
        _clearTemporarySession();
      }

      rethrow;
    } finally {
      // Always release the session cleanup lock.
      if (_localStorage.isSessionClosing) {
        _localStorage.endSessionCleanup();
      }

      _isLoggingOut = false;

      debugPrint('[Session] Session cleanup finished.');
    }
  }

  // Reset password.
  Future<void> resetPassword(String email) async {
    await _authService.resetPassword(email);
  }

  // Change password.
  Future<void> changePassword(
    String currentPassword,
    String newPassword,
  ) async {
    if (_isLoggingOut || _localStorage.isSessionClosing) {
      throw StateError('Logout is currently in progress.');
    }

    await _authService.changePassword(currentPassword, newPassword);
  }
}
