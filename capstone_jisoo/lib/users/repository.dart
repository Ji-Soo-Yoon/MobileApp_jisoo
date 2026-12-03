import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'services.dart';
import '../events/services.dart';
import '../events/notification_service.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository();
});

class AuthRepository {
  final AuthService _authService = AuthService();

  final FirebaseAuth _auth = FirebaseAuth.instance;

  final EventAutoSyncService _autoSync = EventAutoSyncService();

  final NotificationService _notifications = NotificationService();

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

  // Login and start automatic synchronization.
  Future<void> login(String email, String password) async {
    await _autoSync.stopAutoSync();

    await _authService.login(email, password);

    await _startEventAutoSync();

    await _restoreNotifications();
  }

  // Register and start automatic synchronization.
  Future<void> register(String email, String password) async {
    await _autoSync.stopAutoSync();

    await _authService.register(email, password);

    await _startEventAutoSync();

    await _restoreNotifications();
  }

  // Stop synchronization and cancel reminders during logout.
  Future<void> logout() async {
    await _autoSync.stopAutoSync();

    debugPrint('[AutoSync] Stopped before logout.');

    try {
      await _authService.logout();

      await _notifications.cancelAll();

      debugPrint('[Auth] Logout successful.');
    } catch (error) {
      // Restore services if logout fails.
      await _startEventAutoSync();

      await _restoreNotifications();

      rethrow;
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
    await _authService.changePassword(currentPassword, newPassword);
  }
}
