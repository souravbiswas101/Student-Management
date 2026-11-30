import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../errors/app_exception.dart';

/// Email/password login. The app signs in here, then sends the ID token to
/// the EduTrack backend, which knows the role and department.
abstract class LoginService {
  /// True when a login is saved on this phone.
  bool get hasSession;

  /// Throws [LoginException].
  Future<void> signIn(String email, String password);

  /// "Continue with Google": the Google account picker, then Firebase.
  /// Returns false when the user closed the picker. Throws [LoginException].
  Future<bool> signInWithGoogle();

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
/// the app needs no Google Services Gradle plugin. Each value can be set in
/// `.env` (FIREBASE_API_KEY, FIREBASE_APP_ID, …) via
/// `--dart-define-from-file=.env`; a missing or empty one uses the default.
///
/// The Android app id belongs to the package name (applicationId in
/// android/app/build.gradle.kts, `com.edutrack.app`): after registering
/// that package in the Firebase console, put its new app id here and in
/// .env.example.
class FirebaseConfig {
  FirebaseConfig._();

  static const _apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const _appId = String.fromEnvironment('FIREBASE_APP_ID');
  static const _senderId = String.fromEnvironment('FIREBASE_SENDER_ID');
  static const _projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const _bucket = String.fromEnvironment('FIREBASE_STORAGE_BUCKET');
  static const _webClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');

  /// The "Web client" OAuth id of the Firebase project (Firebase console →
  /// Authentication → Sign-in method → Google → Web SDK configuration).
  /// Google sign-in needs it to give the app an ID token for Firebase.
  static String get googleWebClientId => _or(
    _webClientId,
    '328739659198-6abe00aesep3tbkc6r7gb0j6fcg6hovg.apps.googleusercontent.com',
  );

  static String _or(String value, String fallback) =>
      value.trim().isEmpty ? fallback : value.trim();

  static final options = FirebaseOptions(
    apiKey: _or(_apiKey, 'AIzaSyBQxrzCKdO4nXVX-XvQ81IIpXGuZPop2Mw'),
    appId: _or(_appId, '1:328739659198:android:1aa8dd91db65d31b686def'),
    messagingSenderId: _or(_senderId, '328739659198'),
    projectId: _or(_projectId, 'versity-management-ecad3'),
    storageBucket: _or(_bucket, 'versity-management-ecad3.firebasestorage.app'),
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

  bool _googleReady = false;

  @override
  Future<bool> signInWithGoogle() async {
    final google = GoogleSignIn.instance;
    final GoogleSignInAccount account;
    try {
      if (!_googleReady) {
        await google.initialize(
          serverClientId: FirebaseConfig.googleWebClientId,
        );
        _googleReady = true;
      }
      account = await google.authenticate();
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return false;
      throw LoginException(
        'google-${e.code.name}',
        'Google login failed (${e.code.name}). '
            'Check the internet connection and try again.',
      );
    }
    final idToken = account.authentication.idToken;
    if (idToken == null) {
      throw const LoginException(
        'google-no-token',
        'Google did not return a login token. Please try again.',
      );
    }
    try {
      await _auth.signInWithCredential(
        GoogleAuthProvider.credential(idToken: idToken),
      );
    } on FirebaseAuthException catch (e) {
      throw _friendly(e);
    }
    return true;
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
  Future<void> signOut() async {
    await _auth.signOut();
    // So the next "Continue with Google" shows the account picker again.
    if (_googleReady) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
    }
  }

  @override
  Future<void> changePassword(String current, String next) async {
    final user = _auth.currentUser;
    if (user == null || user.email == null) {
      throw const LoginException('no-user', 'Please log in again.');
    }
    if (!user.providerData.any((p) => p.providerId == 'password')) {
      throw const LoginException(
        'no-password',
        'You log in with Google, so there is no EduTrack password to change.',
      );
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
        'This login method is turned off in Firebase. '
            'Ask the admin to turn it on in Firebase console.',
      'account-exists-with-different-credential' =>
        'This email already has a password login. '
            'Log in with your email and password.',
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
