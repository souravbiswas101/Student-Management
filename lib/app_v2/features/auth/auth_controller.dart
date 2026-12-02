import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/supabase/models/models.dart';
import '../../providers.dart';
import 'auth_gateway.dart';
import 'profile_cache.dart';

// ------------------------------------------------------------------- state

sealed class AuthState {
  const AuthState();
}

/// App start: reading the saved session (splash is showing).
class AuthChecking extends AuthState {
  const AuthChecking();
}

class SignedOut extends AuthState {
  const SignedOut([this.message]);

  /// Why the user was signed out (inactive, no profile...), shown on the
  /// login screen.
  final String? message;
}

/// Opened from a password-reset email; must choose a new password.
class PasswordRecovery extends AuthState {
  const PasswordRecovery();
}

class SignedIn extends AuthState {
  const SignedIn(this.profile, {this.offline = false});

  final Profile profile;

  /// Started without internet from the saved profile.
  final bool offline;
}

// --------------------------------------------------------------- providers

/// Overridden in bootstrap (Supabase) and in tests (fake).
final authGatewayProvider = Provider<AuthGateway>(
  (_) => throw UnimplementedError('authGatewayProvider must be overridden'),
);

final profileCacheProvider = Provider<ProfileCache>(
  (_) => throw UnimplementedError('profileCacheProvider must be overridden'),
);

/// Minimum time the splash stays up.
final splashDurationProvider = Provider<Duration>(
  (_) => const Duration(seconds: 1),
);

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

/// The signed-in profile; null for a moment after sign-out, while the
/// router is leaving the signed-in screens.
final currentProfileProvider = Provider<Profile?>((ref) {
  final auth = ref.watch(authControllerProvider);
  return auth is SignedIn ? auth.profile : null;
});

// --------------------------------------------------------------- controller

class AuthController extends Notifier<AuthState> {
  late AuthGateway _gateway;
  late ProfileCache _cache;

  @override
  AuthState build() {
    _gateway = ref.watch(authGatewayProvider);
    _cache = ref.watch(profileCacheProvider);
    final sub = _gateway.events.listen(_onEvent);
    ref.onDispose(sub.cancel);
    unawaited(_restore());
    return const AuthChecking();
  }

  /// App start: use the saved session, if any.
  Future<void> _restore() async {
    final minimum = Future<void>.delayed(ref.read(splashDurationProvider));
    final next = await _resolveSavedSession();
    await minimum;
    if (ref.mounted && state is AuthChecking) state = next;
  }

  Future<AuthState> _resolveSavedSession() async {
    final uid = _gateway.currentUserId;
    if (uid == null) return const SignedOut();
    try {
      return await _accept(await _gateway.fetchProfile(uid));
    } on AuthFailure catch (e) {
      if (e.kind == AuthFailureKind.network) {
        final cached = _cache.read(uid);
        if (cached != null && cached.isActive) {
          return SignedIn(cached, offline: true);
        }
      }
      // Keep the saved session; the next start tries again.
      return SignedOut(e.message);
    }
  }

  /// Decides what a fetched profile means. Signs out when it can't be used.
  Future<AuthState> _accept(Profile? profile) async {
    if (profile == null) {
      await _signOutQuietly();
      return SignedOut(const AuthFailure.noProfile().message);
    }
    if (!profile.isActive) {
      await _signOutQuietly();
      return SignedOut(const AuthFailure.inactive().message);
    }
    await _cache.write(profile);
    return SignedIn(profile);
  }

  /// Throws [AuthFailure] so the login screen can show it inline.
  Future<void> signIn({required String email, required String password}) async {
    final uid = await _gateway.signIn(email: email, password: password);
    final Profile? profile;
    try {
      profile = await _gateway.fetchProfile(uid);
    } on AuthFailure {
      await _signOutQuietly();
      rethrow;
    }
    final next = await _accept(profile);
    if (next is SignedOut) {
      state = const SignedOut();
      throw profile == null
          ? const AuthFailure.noProfile()
          : const AuthFailure.inactive();
    }
    state = next;
  }

  Future<void> signOut() async {
    await _signOutQuietly();
    state = const SignedOut();
  }

  /// Re-reads the profile (app resumed, token refreshed). Signs out if the
  /// account was deactivated meanwhile. Offline: keeps going.
  Future<void> refresh() async {
    final current = state;
    if (current is! SignedIn) return;
    try {
      final next = await _accept(
        await _gateway.fetchProfile(current.profile.id),
      );
      if (ref.mounted) state = next;
    } on AuthFailure {
      // Network or server hiccup: stay signed in with what we have.
    }
  }

  Future<void> sendPasswordReset(String email) =>
      _gateway.sendPasswordReset(email);

  /// Finishes a password reset opened from the email link.
  Future<void> completePasswordReset(String newPassword) async {
    await _gateway.updatePassword(newPassword);
    final uid = _gateway.currentUserId;
    state = uid == null
        ? const SignedOut()
        : await _accept(await _gateway.fetchProfile(uid));
  }

  void _onEvent(AuthEvent event) {
    switch (event) {
      case AuthEvent.passwordRecovery:
        state = const PasswordRecovery();
      case AuthEvent.signedOut:
        // Session ended elsewhere (expired, revoked).
        if (state is SignedIn) {
          unawaited(_cache.clear());
          state = const SignedOut();
        }
      case AuthEvent.refreshed:
        unawaited(refresh());
      case AuthEvent.signedIn:
        break; // signIn() handles its own result.
    }
  }

  Future<void> _signOutQuietly() async {
    await _gateway.signOut();
    await _cache.clear();
    // Saved screens (offline copies) belong to the signed-out user.
    await ref.read(jsonCacheProvider).clear();
  }
}
