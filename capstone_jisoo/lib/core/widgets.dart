import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../users/repository.dart';

import 'config.dart';
import 'routes.dart';
import 'theme.dart';

// Existing RAF2 date and time field.
class EventDateTimeField extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final VoidCallback? onTap;

  const EventDateTimeField({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          suffixIcon: Icon(icon),
        ),
        child: Text(value),
      ),
    );
  }
}

// Common application logo.
class AppLogo extends StatelessWidget {
  final double size;

  const AppLogo({super.key, this.size = 40});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        children: [
          Container(
            width: size,
            height: size,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.notifications,
              color: AppTheme.primaryColor,
              size: size * 0.65,
            ),
          ),
          Positioned(
            top: size * 0.08,
            right: size * 0.08,
            child: Container(
              width: size * 0.24,
              height: size * 0.24,
              decoration: const BoxDecoration(
                color: Colors.red,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// Display the authenticated user's username.
class AppUsername extends StatelessWidget {
  final Color? color;

  const AppUsername({super.key, this.color});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      initialData: FirebaseAuth.instance.currentUser,
      builder: (context, snapshot) {
        final user = snapshot.data;

        if (user == null ||
            FirebaseAuth.instance.currentUser?.uid != user.uid) {
          return const SizedBox.shrink();
        }

        final displayName = user.displayName?.trim();

        final username = displayName != null && displayName.isNotEmpty
            ? displayName
            : user.email?.split('@').first ?? 'User';

        return Text(
          username,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: color,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        );
      },
    );
  }
}

// Track logout progress across application screens.
final logoutInProgressProvider = StateProvider<bool>((ref) => false);

// Common navigation drawer.
class AppDrawer extends ConsumerWidget {
  const AppDrawer({super.key});

  void _navigate(BuildContext context, WidgetRef ref, String path) {
    if (ref.read(logoutInProgressProvider)) {
      return;
    }

    final router = GoRouter.of(context);

    final currentPath = router.routeInformationProvider.value.uri.path;

    Navigator.of(context).pop();

    if (currentPath == path) {
      return;
    }

    // Preserve the previous screen for form routes.
    if (path == AppRoutes.addEvent || path == AppRoutes.changePassword) {
      router.push(path);
    } else {
      router.go(path);
    }
  }

  Widget _menuItem(
    BuildContext context,
    WidgetRef ref,
    IconData icon,
    String title,
    String path,
  ) {
    final isLoggingOut = ref.watch(logoutInProgressProvider);

    final currentPath = GoRouter.of(context)
        .routeInformationProvider
        .value
        .uri
        .path;

    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      selected: currentPath == path,
      selectedColor: AppTheme.primaryColor,
      enabled: !isLoggingOut,
      onTap: isLoggingOut ? null : () => _navigate(context, ref, path),
    );
  }

  // Logout and prevent repeated navigation.
  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    if (ref.read(logoutInProgressProvider)) {
      return;
    }

    final router = GoRouter.of(context);
    final messenger = ScaffoldMessenger.of(context);

    final repository = ref.read(authRepositoryProvider);

    final logoutState = ref.read(logoutInProgressProvider.notifier);

    logoutState.state = true;

    try {
      await repository.logout();

      router.go(AppRoutes.login);
    } catch (error) {
      if (messenger.mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Logout failed: $error')),
        );
      }
    } finally {
      logoutState.state = false;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isLoggingOut = ref.watch(logoutInProgressProvider);

    return Drawer(
      child: SafeArea(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            const DrawerHeader(
              decoration: BoxDecoration(color: AppTheme.primaryColor),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AppLogo(size: 56),

                  SizedBox(height: 10),

                  Text(
                    AppConfig.appName,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  SizedBox(height: 6),

                  AppUsername(color: Colors.white),
                ],
              ),
            ),

            _menuItem(
              context,
              ref,
              Icons.home_outlined,
              'Home',
              AppRoutes.home,
            ),

            _menuItem(
              context,
              ref,
              Icons.add_circle_outline,
              'Add Event',
              AppRoutes.addEvent,
            ),

            _menuItem(
              context,
              ref,
              Icons.event_note,
              'My Events',
              AppRoutes.events,
            ),

            _menuItem(
              context,
              ref,
              Icons.calendar_month,
              'Weekly Calendar',
              AppRoutes.calendar,
            ),

            _menuItem(context, ref, Icons.map_outlined, 'Map', AppRoutes.map),

            _menuItem(
              context,
              ref,
              Icons.photo_library_outlined,
              'My Photos',
              AppRoutes.photos,
            ),

            const Divider(),

            _menuItem(
              context,
              ref,
              Icons.lock_outline,
              'Change Password',
              AppRoutes.changePassword,
            ),

            ListTile(
              leading: isLoggingOut
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.logout, color: Colors.red),

              title: Text(isLoggingOut ? 'Logging out...' : 'Logout'),

              enabled: !isLoggingOut,

              onTap: isLoggingOut ? null : () => _logout(context, ref),
            ),
          ],
        ),
      ),
    );
  }
}

// Common screen layout.
class AppScaffold extends ConsumerWidget {
  final String title;
  final Widget body;
  final bool authenticated;
  final List<Widget>? actions;
  final Widget? floatingActionButton;
  final Widget? bottomNavigationBar;

  const AppScaffold({
    super.key,
    required this.title,
    required this.body,
    this.authenticated = true,
    this.actions,
    this.floatingActionButton,
    this.bottomNavigationBar,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isLoggingOut = ref.watch(logoutInProgressProvider);

    final sessionActive =
        authenticated && FirebaseAuth.instance.currentUser != null;

    return PopScope(
      canPop: !isLoggingOut,

      child: Scaffold(
        drawer: sessionActive ? const AppDrawer() : null,

        drawerEnableOpenDragGesture: sessionActive && !isLoggingOut,

        appBar: AppBar(
          title: Row(
            children: [
              const AppLogo(size: 32),

              const SizedBox(width: 8),

              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,

                  crossAxisAlignment: CrossAxisAlignment.start,

                  children: [
                    Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),

                    if (sessionActive) const AppUsername(color: Colors.white),
                  ],
                ),
              ),
            ],
          ),

          actions: actions == null
              ? null
              : [
                  for (final action in actions!)
                    AbsorbPointer(absorbing: isLoggingOut, child: action),
                ],
        ),

        body: SafeArea(
          child: Stack(
            children: [
              AbsorbPointer(absorbing: isLoggingOut, child: body),

              if (isLoggingOut)
                const Positioned.fill(
                  child: ColoredBox(
                    color: Colors.black26,
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ),
            ],
          ),
        ),

        floatingActionButton: isLoggingOut ? null : floatingActionButton,

        bottomNavigationBar: bottomNavigationBar == null
            ? null
            : AbsorbPointer(
                absorbing: isLoggingOut,
                child: bottomNavigationBar!,
              ),
      ),
    );
  }
}

// Responsive layout for different screen sizes.
class ResponsiveContent extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  final bool scrollable;
  final EdgeInsetsGeometry padding;

  const ResponsiveContent({
    super.key,
    required this.child,
    this.maxWidth = AppConfig.contentMaxWidth,
    this.scrollable = true,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  Widget build(BuildContext context) {
    final content = Align(
      alignment: Alignment.topCenter,

      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),

        child: Padding(padding: padding, child: child),
      ),
    );

    return scrollable ? SingleChildScrollView(child: content) : content;
  }
}
