import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../events/repository.dart';

import 'routes.dart';
import 'theme.dart';
import 'widgets.dart';
import 'local_storage.dart';

// Application configuration.
class AppConfig {
  AppConfig._();

  static const String appName = 'Reminder App';

  static const String testUsername = 'testmyapp';
  static const String testEmail = 'testmyapp@example.com';

  static const double contentMaxWidth = 600;

  static const int defaultReminderMinutes = 30;

  static const String photoDirectoryName = 'photos';
  static const int photoImageQuality = 85;

  // System settings configuration.
  static const String upcomingEventLimitKey = 'upcoming_event_limit';

  static const int defaultUpcomingEventLimit = 5;

  static const List<int> upcomingEventLimitOptions = [3, 5, 10, 20];
}

// Existing RAF3: OpenStreetMap configuration.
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

  static const Duration geocodingTimeout = Duration(seconds: 20);

  static const int geocodingCacheLimit = 100;
}

// System settings provider.
final upcomingEventLimitProvider = FutureProvider.autoDispose<int>((ref) async {
  final userId = ref.watch(eventUserIdProvider);

  if (userId == null || FirebaseAuth.instance.currentUser?.uid != userId) {
    return AppConfig.defaultUpcomingEventLimit;
  }

  try {
    final value = await LocalStorage().getSetting(
      AppConfig.upcomingEventLimitKey,
    );

    if (FirebaseAuth.instance.currentUser?.uid != userId) {
      return AppConfig.defaultUpcomingEventLimit;
    }

    if (value is int && AppConfig.upcomingEventLimitOptions.contains(value)) {
      return value;
    }

    return AppConfig.defaultUpcomingEventLimit;
  } catch (error) {
    debugPrint('[Settings] Load failed: $error');

    return AppConfig.defaultUpcomingEventLimit;
  }
});

// Application home screen.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  Future<void> _openAddEvent(BuildContext context) async {
    final message = await context.push<String>(AppRoutes.addEvent);

    if (!context.mounted) return;

    if (message != null && message.isNotEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  // Display and save system settings.
  Future<void> _openSettings(
    BuildContext context,
    WidgetRef ref,
    int currentLimit,
  ) async {
    final userId = FirebaseAuth.instance.currentUser?.uid;

    if (userId == null) return;

    int selectedLimit = currentLimit;

    final result = await showDialog<int>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('System Settings'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Number of upcoming events displayed '
                    'on the home screen.',
                  ),

                  const SizedBox(height: 16),

                  DropdownButton<int>(
                    value: selectedLimit,
                    isExpanded: true,
                    items: AppConfig.upcomingEventLimitOptions
                        .map(
                          (limit) => DropdownMenuItem<int>(
                            value: limit,
                            child: Text('$limit events'),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value == null) return;

                      setDialogState(() {
                        selectedLimit = value;
                      });
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.of(dialogContext).pop();
                  },
                  child: const Text('Cancel'),
                ),

                FilledButton(
                  onPressed: () {
                    Navigator.of(dialogContext).pop(selectedLimit);
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );

    if (!context.mounted ||
        result == null ||
        FirebaseAuth.instance.currentUser?.uid != userId) {
      return;
    }

    try {
      await LocalStorage().saveSetting(AppConfig.upcomingEventLimitKey, result);

      if (!context.mounted ||
          FirebaseAuth.instance.currentUser?.uid != userId) {
        return;
      }

      ref.invalidate(upcomingEventLimitProvider);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Settings saved successfully.')),
      );

      debugPrint('[Settings] Upcoming event limit: $result');
    } catch (error) {
      if (!context.mounted ||
          FirebaseAuth.instance.currentUser?.uid != userId) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to save settings: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userId = ref.watch(eventUserIdProvider);

    final eventsAsync = ref.watch(eventListProvider);

    final settingsAsync = ref.watch(upcomingEventLimitProvider);

    final upcomingEventLimit =
        settingsAsync.valueOrNull ?? AppConfig.defaultUpcomingEventLimit;

    final dateFormat = DateFormat('MMM d, yyyy');
    final timeFormat = DateFormat('h:mm a');

    return AppScaffold(
      title: AppConfig.appName,

      actions: [
        IconButton(
          tooltip: 'System Settings',
          icon: const Icon(Icons.settings),
          onPressed: userId == null || settingsAsync.isLoading
              ? null
              : () => _openSettings(context, ref, upcomingEventLimit),
        ),
      ],

      body: ResponsiveContent(
        maxWidth: AppConfig.contentMaxWidth,

        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,

          children: [
            const SizedBox(height: 12),

            Text(
              'Welcome Back!',
              style: Theme.of(context).textTheme.headlineSmall,
            ),

            const SizedBox(height: 8),

            const AppUsername(color: AppTheme.primaryColor),

            const SizedBox(height: 28),

            Row(
              children: [
                Expanded(
                  child: Text(
                    'Upcoming Events',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),

                TextButton(
                  onPressed: () {
                    context.push(AppRoutes.events);
                  },
                  child: const Text('View All'),
                ),
              ],
            ),

            const SizedBox(height: 12),

            eventsAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              ),

              error: (error, stackTrace) => Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),

                  child: Column(
                    children: [
                      const Icon(Icons.error_outline, size: 36),

                      const SizedBox(height: 12),

                      const Text('Unable to load events.'),

                      const SizedBox(height: 12),

                      OutlinedButton(
                        onPressed: () {
                          ref.invalidate(eventListProvider);
                        },
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ),

              data: (events) {
                final now = DateTime.now();

                final upcomingEvents =
                    events
                        .where(
                          (event) =>
                              userId != null &&
                              FirebaseAuth.instance.currentUser?.uid ==
                                  userId &&
                              event.userId == userId &&
                              !event.timeInfo.isBefore(now),
                        )
                        .toList()
                      ..sort((a, b) => a.timeInfo.compareTo(b.timeInfo));

                if (upcomingEvents.isEmpty) {
                  return const Card(
                    child: Padding(
                      padding: EdgeInsets.all(28),

                      child: Column(
                        children: [
                          Icon(
                            Icons.event_available,
                            size: 48,
                            color: AppTheme.primaryColor,
                          ),

                          SizedBox(height: 12),

                          Text('No upcoming events.'),

                          SizedBox(height: 6),

                          Text(
                            'Tap Add Event to create one.',
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return Column(
                  children: [
                    for (final event in upcomingEvents.take(upcomingEventLimit))
                      Card(
                        child: ListTile(
                          contentPadding: const EdgeInsets.all(16),

                          leading: const Icon(
                            Icons.event_note,
                            color: AppTheme.primaryColor,
                          ),

                          title: Text(
                            event.title,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),

                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 8),

                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,

                              children: [
                                Text(
                                  dateFormat.format(event.timeInfo.toLocal()),
                                ),

                                Text(
                                  timeFormat.format(event.timeInfo.toLocal()),
                                ),

                                Text(
                                  event.location.isEmpty
                                      ? 'No location'
                                      : event.location,
                                ),
                              ],
                            ),
                          ),

                          trailing: const Icon(Icons.chevron_right),

                          onTap: () {
                            context.push(
                              '${AppRoutes.eventDetail}/'
                              '${Uri.encodeComponent(event.eventId)}',
                            );
                          },
                        ),
                      ),
                  ],
                );
              },
            ),

            const SizedBox(height: 24),

            ElevatedButton.icon(
              onPressed: userId == null ? null : () => _openAddEvent(context),

              icon: const Icon(Icons.add),

              label: const Text('Add Event'),
            ),

            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
