import 'package:firebase_auth/firebase_auth.dart';

import '../core/config.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;

  // Convert the default test username to a Firebase email.
  String _resolveEmail(String usernameOrEmail) {
    final input = usernameOrEmail.trim();

    if (input.toLowerCase() == AppConfig.testUsername.toLowerCase()) {
      return AppConfig.testEmail;
    }

    return input;
  }

  // RAF1: Login.
  Future<UserCredential> login(String email, String password) async {
    return await _auth.signInWithEmailAndPassword(
      email: _resolveEmail(email),
      password: password,
    );
  }

  // RAF1: Register.
  Future<UserCredential> register(String email, String password) async {
    return await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  }

  // RAF1: Logout.
  Future<void> logout() async {
    await _auth.signOut();
  }

  // Get the authenticated user.
  User? getCurrentUser() {
    return _auth.currentUser;
  }

  // RAF1: Reset password.
  Future<void> resetPassword(String email) async {
    await _auth.sendPasswordResetEmail(email: _resolveEmail(email));
  }

  // RAF1: Change password.
  Future<void> changePassword(
    String currentPassword,
    String newPassword,
  ) async {
    final user = _auth.currentUser;

    if (user == null || user.email == null) {
      throw Exception('No user logged in');
    }

    final credential = EmailAuthProvider.credential(
      email: user.email!,
      password: currentPassword,
    );

    await user.reauthenticateWithCredential(credential);

    await user.updatePassword(newPassword);
  }
}
