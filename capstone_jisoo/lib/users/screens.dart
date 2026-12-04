import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'repository.dart';

import '../core/config.dart';
import '../core/routes.dart';
import '../core/theme.dart';
import '../core/widgets.dart';

// ==================================================
// Common authentication utilities
// ==================================================

void showAuthMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

void returnToPreviousScreen(BuildContext context, String fallbackRoute) {
  if (context.canPop()) {
    context.pop();
  } else {
    context.go(fallbackRoute);
  }
}

// ==================================================
// Login Screen
// ==================================================

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final emailController = TextEditingController();
  final passwordController = TextEditingController();

  bool _isLoading = false;
  bool _hidePassword = true;

  AuthRepository get authRepository => ref.read(authRepositoryProvider);

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();

    super.dispose();
  }

  Future<void> _login() async {
    if (_isLoading) return;

    final username = emailController.text.trim();
    final password = passwordController.text;

    if (username.isEmpty || password.isEmpty) {
      showAuthMessage(context, 'Please enter your username and password.');
      return;
    }

    setState(() => _isLoading = true);

    try {
      await authRepository.login(username, password);

      if (!mounted) return;

      // Navigate to Home after successful authentication.
      context.go(AppRoutes.home);
    } catch (error) {
      if (!mounted) return;

      showAuthMessage(context, 'Login Error: $error');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ResponsiveContent(
          maxWidth: AppConfig.contentMaxWidth,

          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,

            children: [
              const SizedBox(height: 24),

              // Application logo and header.
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 30,
                ),

                decoration: BoxDecoration(
                  color: AppTheme.primaryColor,

                  borderRadius: BorderRadius.circular(12),
                ),

                child: const Column(
                  children: [
                    AppLogo(size: 80),

                    SizedBox(height: 16),

                    Text(
                      AppConfig.appName,
                      textAlign: TextAlign.center,

                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 36),

              Text(
                'Welcome Back!',
                textAlign: TextAlign.center,

                style: Theme.of(context).textTheme.headlineSmall,
              ),

              const SizedBox(height: 28),

              // Username or email.
              TextField(
                controller: emailController,

                enabled: !_isLoading,

                keyboardType: TextInputType.emailAddress,

                textInputAction: TextInputAction.next,

                decoration: const InputDecoration(
                  labelText: 'Username',
                  hintText: 'Username or email',

                  prefixIcon: Icon(Icons.person_outline),
                ),
              ),

              const SizedBox(height: 16),

              // Password.
              TextField(
                controller: passwordController,

                enabled: !_isLoading,

                obscureText: _hidePassword,

                textInputAction: TextInputAction.done,

                onSubmitted: (_) => _login(),

                decoration: InputDecoration(
                  labelText: 'Password',

                  prefixIcon: const Icon(Icons.lock_outline),

                  suffixIcon: IconButton(
                    onPressed: () {
                      setState(() {
                        _hidePassword = !_hidePassword;
                      });
                    },

                    icon: Icon(
                      _hidePassword ? Icons.visibility_off : Icons.visibility,
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 28),

              // Login button.
              ElevatedButton(
                onPressed: _isLoading ? null : _login,

                child: _isLoading
                    ? const SizedBox(
                        width: 22,
                        height: 22,

                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Login'),
              ),

              const SizedBox(height: 12),

              // Registration button.
              ElevatedButton(
                onPressed: _isLoading
                    ? null
                    : () {
                        context.push(AppRoutes.register);
                      },

                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.secondaryColor,

                  foregroundColor: Colors.white,
                ),

                child: const Text('Register'),
              ),

              const SizedBox(height: 12),

              // Forgot password.
              TextButton(
                onPressed: _isLoading
                    ? null
                    : () {
                        context.push(AppRoutes.forgotPassword);
                      },

                child: const Text(
                  'Forgot Password?',

                  style: TextStyle(decoration: TextDecoration.underline),
                ),
              ),

              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

// ==================================================
// Register Screen
// ==================================================

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final emailController = TextEditingController();
  final passwordController = TextEditingController();

  final confirmPasswordController = TextEditingController();

  bool _isLoading = false;

  AuthRepository get authRepository => ref.read(authRepositoryProvider);

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    confirmPasswordController.dispose();

    super.dispose();
  }

  Future<void> _register() async {
    if (_isLoading) return;

    final email = emailController.text.trim();
    final password = passwordController.text;
    final confirmPassword = confirmPasswordController.text;

    if (email.isEmpty || password.isEmpty || confirmPassword.isEmpty) {
      showAuthMessage(context, 'Please fill in all fields.');
      return;
    }

    if (!email.contains('@')) {
      showAuthMessage(context, 'Please enter a valid email address.');
      return;
    }

    if (password != confirmPassword) {
      showAuthMessage(context, 'Passwords do not match.');
      return;
    }

    if (password.length < 6) {
      showAuthMessage(context, 'Password must be at least 6 characters.');
      return;
    }

    setState(() => _isLoading = true);

    try {
      await authRepository.register(email, password);

      if (!mounted) return;

      context.go(AppRoutes.home);
    } catch (error) {
      if (!mounted) return;

      showAuthMessage(context, 'Registration Error: $error');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Register',
      authenticated: false,

      body: ResponsiveContent(
        maxWidth: AppConfig.contentMaxWidth,

        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,

          children: [
            const SizedBox(height: 24),

            const Center(child: AppLogo(size: 72)),

            const SizedBox(height: 20),

            Text(
              'Create Account',
              textAlign: TextAlign.center,

              style: Theme.of(context).textTheme.headlineSmall,
            ),

            const SizedBox(height: 28),

            TextField(
              controller: emailController,

              enabled: !_isLoading,

              keyboardType: TextInputType.emailAddress,

              decoration: const InputDecoration(
                labelText: 'Email',

                prefixIcon: Icon(Icons.email_outlined),
              ),
            ),

            const SizedBox(height: 16),

            TextField(
              controller: passwordController,

              enabled: !_isLoading,

              obscureText: true,

              decoration: const InputDecoration(
                labelText: 'Password',

                prefixIcon: Icon(Icons.lock_outline),
              ),
            ),

            const SizedBox(height: 16),

            TextField(
              controller: confirmPasswordController,

              enabled: !_isLoading,

              obscureText: true,

              decoration: const InputDecoration(
                labelText: 'Confirm Password',

                prefixIcon: Icon(Icons.lock_outline),
              ),
            ),

            const SizedBox(height: 28),

            ElevatedButton(
              onPressed: _isLoading ? null : _register,

              child: _isLoading
                  ? const SizedBox(
                      width: 22,
                      height: 22,

                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Create Account'),
            ),

            const SizedBox(height: 12),

            OutlinedButton(
              onPressed: _isLoading
                  ? null
                  : () {
                      context.go(AppRoutes.login);
                    },

              child: const Text('Cancel'),
            ),

            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

// ==================================================
// Forgot Password Screen
// ==================================================

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final emailController = TextEditingController();

  bool _isLoading = false;

  @override
  void dispose() {
    emailController.dispose();

    super.dispose();
  }

  Future<void> _resetPassword() async {
    if (_isLoading) return;

    final email = emailController.text.trim();

    if (email.isEmpty) {
      showAuthMessage(context, 'Please enter your email.');
      return;
    }

    setState(() => _isLoading = true);

    try {
      await ref.read(authRepositoryProvider).resetPassword(email);

      if (!mounted) return;

      showAuthMessage(
        context,
        'If an account exists, a reset email will be sent.',
      );

      emailController.clear();
    } catch (error) {
      if (!mounted) return;

      showAuthMessage(context, 'Password Reset Error: $error');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Forgot Password',
      authenticated: false,

      body: ResponsiveContent(
        maxWidth: AppConfig.contentMaxWidth,

        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,

          children: [
            const SizedBox(height: 24),

            const Center(child: AppLogo(size: 72)),

            const SizedBox(height: 20),

            Text(
              'Reset Password',
              textAlign: TextAlign.center,

              style: Theme.of(context).textTheme.headlineSmall,
            ),

            const SizedBox(height: 16),

            const Text(
              'Enter your email to reset your password.',

              textAlign: TextAlign.center,
            ),

            const SizedBox(height: 24),

            TextField(
              controller: emailController,

              enabled: !_isLoading,

              keyboardType: TextInputType.emailAddress,

              decoration: const InputDecoration(
                labelText: 'Email',

                prefixIcon: Icon(Icons.email_outlined),
              ),
            ),

            const SizedBox(height: 24),

            ElevatedButton(
              onPressed: _isLoading ? null : _resetPassword,

              child: _isLoading
                  ? const SizedBox(
                      width: 22,
                      height: 22,

                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Send Reset Email'),
            ),

            const SizedBox(height: 12),

            OutlinedButton(
              onPressed: _isLoading
                  ? null
                  : () {
                      context.go(AppRoutes.login);
                    },

              child: const Text('Back to Login'),
            ),

            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

// ==================================================
// Change Password Screen
// ==================================================

class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  ConsumerState<ChangePasswordScreen> createState() =>
      _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final currentPasswordController = TextEditingController();

  final newPasswordController = TextEditingController();

  final confirmPasswordController = TextEditingController();

  bool _isLoading = false;

  @override
  void dispose() {
    currentPasswordController.dispose();
    newPasswordController.dispose();
    confirmPasswordController.dispose();

    super.dispose();
  }

  Future<void> _changePassword() async {
    if (_isLoading) return;

    final currentPassword = currentPasswordController.text;

    final newPassword = newPasswordController.text;

    final confirmPassword = confirmPasswordController.text;

    if (currentPassword.isEmpty ||
        newPassword.isEmpty ||
        confirmPassword.isEmpty) {
      showAuthMessage(context, 'Please fill in all fields.');
      return;
    }

    if (newPassword != confirmPassword) {
      showAuthMessage(context, 'Passwords do not match.');
      return;
    }

    if (newPassword.length < 6) {
      showAuthMessage(context, 'Password must be at least 6 characters.');
      return;
    }

    setState(() => _isLoading = true);

    try {
      await ref
          .read(authRepositoryProvider)
          .changePassword(currentPassword, newPassword);

      if (!mounted) return;

      currentPasswordController.clear();
      newPasswordController.clear();
      confirmPasswordController.clear();

      showAuthMessage(context, 'Password changed successfully.');

      if (context.canPop()) {
        context.pop(true);
      } else {
        context.go(AppRoutes.home);
      }
    } catch (error) {
      if (!mounted) return;

      showAuthMessage(context, 'Change Password Error: $error');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Change Password',

      body: ResponsiveContent(
        maxWidth: AppConfig.contentMaxWidth,

        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,

          children: [
            const SizedBox(height: 24),

            const Center(child: AppLogo(size: 72)),

            const SizedBox(height: 20),

            Text(
              'Change Password',
              textAlign: TextAlign.center,

              style: Theme.of(context).textTheme.headlineSmall,
            ),

            const SizedBox(height: 28),

            TextField(
              controller: currentPasswordController,

              enabled: !_isLoading,

              obscureText: true,

              decoration: const InputDecoration(
                labelText: 'Current Password',

                prefixIcon: Icon(Icons.lock_outline),
              ),
            ),

            const SizedBox(height: 16),

            TextField(
              controller: newPasswordController,

              enabled: !_isLoading,

              obscureText: true,

              decoration: const InputDecoration(
                labelText: 'New Password',

                prefixIcon: Icon(Icons.lock_outline),
              ),
            ),

            const SizedBox(height: 16),

            TextField(
              controller: confirmPasswordController,

              enabled: !_isLoading,

              obscureText: true,

              decoration: const InputDecoration(
                labelText: 'Confirm New Password',

                prefixIcon: Icon(Icons.lock_outline),
              ),
            ),

            const SizedBox(height: 28),

            ElevatedButton(
              onPressed: _isLoading ? null : _changePassword,

              child: _isLoading
                  ? const SizedBox(
                      width: 22,
                      height: 22,

                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Change Password'),
            ),

            const SizedBox(height: 12),

            OutlinedButton(
              onPressed: _isLoading
                  ? null
                  : () {
                      returnToPreviousScreen(context, AppRoutes.home);
                    },

              child: const Text('Cancel'),
            ),

            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
