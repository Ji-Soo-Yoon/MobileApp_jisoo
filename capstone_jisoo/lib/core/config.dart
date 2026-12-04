import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../users/repository.dart';
import '../users/screens.dart';
import '../photos/screens.dart';
import '../events/screens.dart';
import '../maps/screens.dart';

// RAF3: OpenStreetMap configuration
class MapConfig {
  static const String tileUrl =
      'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  static const String userAgentPackageName = 'com.example.capstone_jisoo';

  static const double initialLatitude = 33.573;
  static const double initialLongitude = -85.099;
  static const double initialZoom = 15.0;
  static const double minZoom = 3.0;
  static const double maxZoom = 19.0;

  static const String attribution = '© OpenStreetMap contributors';

  // RAF3 Step 5: Geocoding configuration
  static const Duration geocodingTimeout = Duration(seconds: 20);

  static const int geocodingCacheLimit = 100;
}

// Home screen
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text('Welcome!', style: TextStyle(fontSize: 24)),
                const SizedBox(height: 20),

                Text(
                  user?.email ?? 'No User',
                  style: const TextStyle(fontSize: 18),
                ),
                const SizedBox(height: 20),

                // RAF1: Logout
                ElevatedButton(
                  onPressed: () async {
                    await ref.read(authRepositoryProvider).logout();

                    if (!context.mounted) return;

                    Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(builder: (_) => const LoginScreen()),
                    );
                  },
                  child: const Text('Logout'),
                ),

                // RAF1: Change password
                ElevatedButton(
                  onPressed: () async {
                    final changed = await Navigator.push<bool>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const ChangePasswordScreen(),
                      ),
                    );

                    if (!context.mounted) return;

                    if (changed == true) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Password changed successfully'),
                        ),
                      );
                    }
                  },
                  child: const Text('Change Password'),
                ),
                const SizedBox(height: 10),

                // RAF4: Photo management
                ElevatedButton(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const PhotoScreen()),
                    );
                  },
                  child: const Text('My Photos'),
                ),
                const SizedBox(height: 10),

                // RAF2: Add event
                ElevatedButton(
                  onPressed: () async {
                    final message = await Navigator.push<String>(
                      context,
                      MaterialPageRoute(builder: (_) => const AddEventScreen()),
                    );

                    if (!context.mounted) return;

                    if (message != null) {
                      ScaffoldMessenger.of(context)
                          .showSnackBar(SnackBar(content: Text(message)));
                    }
                  },
                  child: const Text('Add Event'),
                ),
                const SizedBox(height: 10),

                // RAF2: Event list
                ElevatedButton(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const EventListScreen(),
                      ),
                    );
                  },
                  child: const Text('My Events'),
                ),
                const SizedBox(height: 10),

                // RAF2: Weekly calendar
                ElevatedButton(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const WeeklyCalendarScreen(),
                      ),
                    );
                  },
                  child: const Text('Weekly Calendar'),
                ),
                const SizedBox(height: 10),

                // RAF3: OpenStreetMap screen
                ElevatedButton(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const MapScreen()),
                    );
                  },
                  child: const Text('Map'),
                ),
                const SizedBox(height: 10),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
