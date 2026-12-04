import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'firebase_options.dart';

import 'core/config.dart';
import 'core/routes.dart';
import 'core/theme.dart';
import 'core/local_storage.dart';

import 'events/notification_service.dart';
import 'events/services.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Firebase.
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // Initialize the common SQLite local storage.
  final localStorage = LocalStorage();

  try {
    await localStorage.database;

    debugPrint('[LocalStorage] SQLite initialized successfully.');
  } catch (error) {
    debugPrint('[LocalStorage] Initialization failed: $error');
  }

  // Initialize the existing notification service.
  final notifications = NotificationService();

  try {
    await notifications.initialize();
  } catch (error) {
    debugPrint('[Notification] Initialization failed: $error');
  }

  // Initialize the existing automatic sync service.
  final autoSync = EventAutoSyncService();

  // Restore reminders when authentication changes.
  FirebaseAuth.instance.authStateChanges().listen((user) async {
    try {
      if (user == null) {
        await notifications.cancelAll();
      } else {
        await notifications.restoreForUser(user.uid);
      }
    } catch (error) {
      debugPrint('[Notification] Auth restore failed: $error');
    }
  });

  // Reconcile reminders after automatic synchronization.
  autoSync.syncCompleted.listen((userId) async {
    try {
      if (FirebaseAuth.instance.currentUser?.uid == userId) {
        await notifications.restoreForUser(userId);
      }
    } catch (error) {
      debugPrint('[Notification] Sync restore failed: $error');
    }
  });

  // Restore automatic synchronization for an existing session.
  final currentUser = FirebaseAuth.instance.currentUser;

  if (currentUser != null) {
    try {
      await autoSync.startAutoSync(currentUser.uid);

      debugPrint('[AutoSync] Existing user session restored.');
    } catch (error) {
      debugPrint('[AutoSync] Session restore failed: $error');
    }
  }

  // Start the Flutter application.
  runApp(const ProviderScope(child: MyApp()));
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      routerConfig: AppRouter.router,
    );
  }
}
