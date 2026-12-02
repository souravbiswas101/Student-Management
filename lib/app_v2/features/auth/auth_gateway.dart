import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' show ClientException;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/app_exception.dart';
import '../../../data/supabase/models/models.dart';
import '../../../data/supabase/repositories/repositories.dart';
import '../../config.dart';

enum AuthFailureKind {
  wrongCredentials,
  network,
  inactive,
  noProfile,
  emailNotConfirmed,
  rateLimited,
  weakPassword,
  unknown,
}

/// A login problem with a message that can be shown to the user as-is.
class AuthFailure implements Exception {
  const AuthFailure(this.kind, this.message);

  const AuthFailure.wrongCredentials()
    : this(AuthFailureKind.wrongCredentials, 'Wrong email or password.');
  const AuthFailure.network()
    : this(
        AuthFailureKind.network,
        'No internet connection. Check your connection and try again.',
      );
  const AuthFailure.inactive()
    : this(
        AuthFailureKind.inactive,
        'Your account is inactive, contact admin.',
      );
  const AuthFailure.noProfile()
    : this(
        AuthFailureKind.noProfile,
        'Your account is not set up yet, contact admin.',
      );

  final AuthFailureKind kind;
  final String message;

  @override
  String toString() => message;
}

enum AuthEvent { signedIn, signedOut, passwordRecovery, refreshed }

/// Everything the app needs from the auth backend. The Supabase version is
/// below; tests use a fake.
abstract class AuthGateway {
  /// User id of the session saved on this phone, if any.
  String? get currentUserId;

  Stream<AuthEvent> get events;

  /// Returns the user id. Throws [AuthFailure].
  Future<String> signIn({required String email, required String password});

  /// Always clears the local session, even when offline.
  Future<void> signOut();

  /// Null when the user has no profile row. Throws [AuthFailure].
  Future<Profile?> fetchProfile(String userId);

  Future<void> sendPasswordReset(String email);

  Future<void> updatePassword(String newPassword);
}

class SupabaseAuthGateway implements AuthGateway {
  SupabaseAuthGateway(this.client) : _profiles = ProfileRepository(client);

  final SupabaseClient client;
  final ProfileRepository _profiles;

  GoTrueClient get _auth => client.auth;

  @override
  String? get currentUserId => _auth.currentSession?.user.id;

  @override
  Stream<AuthEvent> get events => _auth.onAuthStateChange
      .map(
        (s) => switch (s.event) {
          AuthChangeEvent.signedIn => AuthEvent.signedIn,
          AuthChangeEvent.signedOut => AuthEvent.signedOut,
          AuthChangeEvent.passwordRecovery => AuthEvent.passwordRecovery,
          AuthChangeEvent.tokenRefreshed ||
          AuthChangeEvent.userUpdated => AuthEvent.refreshed,
          _ => null,
        },
      )
      .where((e) => e != null)
      .cast<AuthEvent>();

  @override
  Future<String> signIn({required String email, required String password}) =>
      _guard(() async {
        final res = await _auth.signInWithPassword(
          email: email.trim(),
          password: password,
        );
        final user = res.user;
        if (user == null) throw const AuthFailure.wrongCredentials();
        return user.id;
      });

  @override
  Future<void> signOut() async {
    try {
      await _auth.signOut(scope: SignOutScope.local);
    } catch (_) {
      // Local sign-out still clears the saved session.
    }
  }

  @override
  Future<Profile?> fetchProfile(String userId) =>
      _guard(() => _profiles.byId(userId));

  @override
  Future<void> sendPasswordReset(String email) => _guard(
    () => _auth.resetPasswordForEmail(
      email.trim(),
      redirectTo: AppConfig.authRedirectUrl,
    ),
  );

  @override
  Future<void> updatePassword(String newPassword) =>
      _guard(() => _auth.updateUser(UserAttributes(password: newPassword)));

  static Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on AuthFailure {
      rethrow;
    } on AuthException catch (e) {
      throw mapAuthException(e);
    } on NetworkException {
      throw const AuthFailure.network();
    } on AppException catch (e) {
      throw AuthFailure(AuthFailureKind.unknown, e.message);
    } on SocketException {
      throw const AuthFailure.network();
    } on ClientException {
      throw const AuthFailure.network();
    } on TimeoutException {
      throw const AuthFailure.network();
    }
  }

  static AuthFailure mapAuthException(AuthException e) {
    if (e is AuthRetryableFetchException) return const AuthFailure.network();
    return switch (e.code) {
      'invalid_credentials' => const AuthFailure.wrongCredentials(),
      'email_not_confirmed' => const AuthFailure(
        AuthFailureKind.emailNotConfirmed,
        'Confirm your email address first. Check your inbox for the link.',
      ),
      'user_banned' => const AuthFailure.inactive(),
      'over_request_rate_limit' ||
      'over_email_send_rate_limit' => const AuthFailure(
        AuthFailureKind.rateLimited,
        'Too many attempts. Wait a minute and try again.',
      ),
      'weak_password' ||
      'same_password' => AuthFailure(AuthFailureKind.weakPassword, e.message),
      _ when e.message.contains('Invalid login credentials') =>
        const AuthFailure.wrongCredentials(),
      _ => AuthFailure(AuthFailureKind.unknown, e.message),
    };
  }
}
