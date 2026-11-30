import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../errors/app_exception.dart';

/// Email/password login. The app signs in here, then sends the ID token to
/// the EduTrack backend, which knows the role and department.
abstract class LoginService {
  /// True when a login is saved on this phone.
  bool get hasSession;

  /// Throws [LoginException].
  Future<void> signIn(String email, String password);

  /// The current ID token (refreshed automatically when it is old), or
  /// null when nobody is signed in.
  Future<String?> idToken();

  Future<void> signOut();

  /// Throws [LoginException] (e.g. the current password is wrong).
  Future<void> changePassword(String current, String next);
}

/// A login error with a message the UI can show. [code] is Firebase's
/// error code, e.g. `invalid-credential`, `user-disabled`.
class LoginException extends AppException {
  const LoginException(this.code, super.message);

  final String code;

  /// Firebase couldn't confirm the email + password. The account may
  /// still be an old (pre-Firebase) one that the backend can move over.
  bool get maybeOldAccount =>
      code == 'invalid-credential' ||
      code == 'user-not-found' ||
      code == 'wrong-password' ||
      code == 'INVALID_LOGIN_CREDENTIALS';
}

/// Firebase project settings (from google-services.json). Given in code so
/// the app needs no Google Services Gradle plugin.
class FirebaseConfig {
  FirebaseConfig._();

  static const options = FirebaseOptions(
    apiKey: 'AIzaSyBQxrzCKdO4nXVX-XvQ81IIpXGuZPop2Mw',
    appId: '1:328739659198:android:c350242afb7e714d686def',
    messagingSenderId: '328739659198',
    projectId: 'versity-management-ecad3',
    storageBucket: 'versity-management-ecad3.firebasestorage.app',
  );
}

class FirebaseLoginService implements LoginService {
  FirebaseLoginService([FirebaseAuth? auth])
    : _auth = auth ?? FirebaseAuth.instance;

  final FirebaseAuth _auth;

  @override
  bool get hasSession => _auth.currentUser != null;

  @override
  Future<void> signIn(String email, String password) async {
    try {
      await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      throw _friendly(e);
    }
  }

  @override
  Future<String?> idToken() async {
    try {
      return await _auth.currentUser?.getIdToken();
    } on FirebaseAuthException catch (e) {
      // Disabled / deleted login, or the session was ended by the admin.
      throw _friendly(e);
    }
  }

  @override
  Future<void> signOut() => _auth.signOut();

  @override
  Future<void> changePassword(String current, String next) async {
    final user = _auth.currentUser;
    if (user == null || user.email == null) {
      throw const LoginException('no-user', 'Please log in again.');
    }
    try {
      await user.reauthenticateWithCredential(
        EmailAuthProvider.credential(email: user.email!, password: current),
      );
      await user.updatePassword(next);
    } on FirebaseAuthException catch (e) {
      final f = _friendly(e);
      throw f.maybeOldAccount
          ? LoginException(e.code, 'Current password is wrong.')
          : f;
    }
  }

  static LoginException _friendly(FirebaseAuthException e) {
    final message = switch (e.code) {
      'invalid-credential' ||
      'user-not-found' ||
      'wrong-password' ||
      'INVALID_LOGIN_CREDENTIALS' => 'Wrong email or password.',
      'invalid-email' => 'Enter a valid email.',
      'configuration-not-found' || 'CONFIGURATION_NOT_FOUND' =>
        'Firebase login is not set up yet. Ask the admin to open '
            'Firebase console → Authentication → Get started.',
      'operation-not-allowed' =>
        'Email/Password login is turned off in Firebase. '
            'Ask the admin to turn it on in Firebase console.',
      'user-disabled' => 'Your access is disabled. Please contact the admin.',
      'too-many-requests' =>
        'Too many tries. Please wait a few minutes and try again.',
      'network-request-failed' =>
        'No internet connection. Please check it and try again.',
      'weak-password' => 'Password must be at least 6 characters.',
      'requires-recent-login' ||
      'user-token-expired' => 'Session expired. Please log in again.',
      _ => e.message ?? 'Login failed (${e.code}).',
    };
    return LoginException(e.code, message);
  }
}
