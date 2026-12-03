import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'firebase_options.dart';
import 'users/screens.dart';
import 'events/notification_service.dart';
import 'events/services.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  final notifications = NotificationService();

  try {
    await notifications.initialize();
  } catch (error) {
    debugPrint('[Notification] Initialization failed: $error');
  }

  // Restore reminders when authentication changes.
  FirebaseAuth.instance.authStateChanges().listen((user) async {
    if (user == null) {
      await notifications.cancelAll();
    } else {
      await notifications.restoreForUser(user.uid);
    }
  });

  // Reconcile reminders after automatic synchronization.
  EventAutoSyncService().syncCompleted.listen((userId) async {
    if (FirebaseAuth.instance.currentUser?.uid == userId) {
      await notifications.restoreForUser(userId);
    }
  });

  runApp(const ProviderScope(child: MyApp()));
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(home: LoginScreen());
  }
}
