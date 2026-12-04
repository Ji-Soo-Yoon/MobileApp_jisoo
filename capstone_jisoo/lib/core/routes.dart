import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:go_router/go_router.dart';

import 'config.dart';
import 'widgets.dart' show AppScaffold, ResponsiveContent;

import '../users/screens.dart';
import '../events/screens.dart';
import '../events/models.dart';
import '../maps/screens.dart';
import '../photos/screens.dart';

// Application route paths.
class AppRoutes {
  AppRoutes._();

  static const String login = '/login';
  static const String register = '/register';
  static const String forgotPassword = '/forgot-password';
  static const String changePassword = '/change-password';

  static const String home = '/home';
  static const String events = '/events';
  static const String addEvent = '/events/add';
  static const String eventDetail = '/events/detail';
  static const String editEvent = '/events/edit';

  static const String calendar = '/calendar';
  static const String map = '/map';
  static const String photos = '/photos';
}

// Refresh routing when authentication changes.
class AuthRouterRefresh extends ChangeNotifier {
  late final StreamSubscription<User?> _subscription;

  AuthRouterRefresh() {
    _subscription = FirebaseAuth.instance.authStateChanges().listen((_) {
      notifyListeners();
    });
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}

// Central application router.
class AppRouter {
  AppRouter._();

  static final GoRouter router = GoRouter(
    initialLocation: AppRoutes.login,

    refreshListenable: AuthRouterRefresh(),

    redirect: (context, state) {
      final user = FirebaseAuth.instance.currentUser;
      final path = state.uri.path;

      final isPublicRoute =
          path == AppRoutes.login ||
          path == AppRoutes.register ||
          path == AppRoutes.forgotPassword;

      // Handle the root route.
      if (path == '/') {
        return user == null ? AppRoutes.login : AppRoutes.home;
      }

      // Prevent unauthenticated access.
      if (user == null && !isPublicRoute) {
        return AppRoutes.login;
      }

      // Redirect authenticated users to Home.
      if (user != null && isPublicRoute) {
        return AppRoutes.home;
      }

      return null;
    },

    routes: [
      // Initial route.
      GoRoute(
        path: '/',
        redirect: (context, state) {
          return FirebaseAuth.instance.currentUser == null
              ? AppRoutes.login
              : AppRoutes.home;
        },
      ),

      // RAF1: Login.
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => const LoginScreen(),
      ),

      // RAF1: Registration.
      GoRoute(
        path: AppRoutes.register,
        builder: (context, state) => const RegisterScreen(),
      ),

      // RAF1: Forgot password.
      GoRoute(
        path: AppRoutes.forgotPassword,
        builder: (context, state) => const ForgotPasswordScreen(),
      ),

      // RAF1: Change password.
      GoRoute(
        path: AppRoutes.changePassword,
        builder: (context, state) => const ChangePasswordScreen(),
      ),

      // Home screen.
      GoRoute(
        path: AppRoutes.home,
        builder: (context, state) => const HomeScreen(),
      ),

      // RAF2: Event list.
      GoRoute(
        path: AppRoutes.events,
        builder: (context, state) => const EventListScreen(),
      ),

      // RAF2: Add event.
      GoRoute(
        path: AppRoutes.addEvent,
        builder: (context, state) => const AddEventScreen(),
      ),

      // RAF2: Event detail.
      GoRoute(
        path: '${AppRoutes.eventDetail}/:eventId',
        builder: (context, state) {
          final eventId = state.pathParameters['eventId']!;

          return EventDetailScreen(eventId: eventId);
        },
      ),

      // RAF2: Edit event.
      GoRoute(
        path: AppRoutes.editEvent,

        redirect: (context, state) {
          final event = state.extra;
          final user = FirebaseAuth.instance.currentUser;

          if (user == null) {
            return AppRoutes.login;
          }

          if (event is! Event || event.userId != user.uid) {
            return AppRoutes.events;
          }

          return null;
        },

        builder: (context, state) {
          return EditEventScreen(event: state.extra as Event);
        },
      ),

      // RAF2: Weekly calendar.
      GoRoute(
        path: AppRoutes.calendar,
        builder: (context, state) => const WeeklyCalendarScreen(),
      ),

      // RAF3: Map.
      GoRoute(
        path: AppRoutes.map,
        builder: (context, state) => const MapScreen(),
      ),

      // RAF4: Photo management.
      GoRoute(
        path: AppRoutes.photos,
        builder: (context, state) => const PhotoScreen(),
      ),
    ],

    // Handle unknown routes using the common application UI.
    errorBuilder: (context, state) {
      final isAuthenticated = FirebaseAuth.instance.currentUser != null;

      return AppScaffold(
        title: AppConfig.appName,

        authenticated: isAuthenticated,

        body: ResponsiveContent(
          maxWidth: AppConfig.contentMaxWidth,

          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 48),

              const Icon(Icons.error_outline, size: 64),

              const SizedBox(height: 16),

              Text(
                'Page not found',
                style: Theme.of(context).textTheme.headlineSmall,
              ),

              const SizedBox(height: 12),

              const Text(
                'The requested page is unavailable.',
                textAlign: TextAlign.center,
              ),

              const SizedBox(height: 24),

              ElevatedButton.icon(
                onPressed: () {
                  context.go(
                    isAuthenticated ? AppRoutes.home : AppRoutes.login,
                  );
                },

                icon: Icon(isAuthenticated ? Icons.home : Icons.login),

                label: Text(
                  isAuthenticated ? 'Return to Home' : 'Return to Login',
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
