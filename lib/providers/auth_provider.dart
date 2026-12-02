import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../core/errors/app_exception.dart';
import '../core/services/api_client.dart';
import '../core/services/key_value_store.dart';
import '../core/services/login_service.dart';
import '../data/models/app_user.dart';
import '../data/models/department.dart';
import '../data/models/user_role.dart';
import '../data/services/edutrack_api.dart';

/// Who is logged in. The login itself is Firebase Authentication
/// ([LoginService]); the EduTrack server gives the role and department.
/// Logs the user out as soon as the server says the login is no longer
/// valid (Admin turned access off, deleted the account, or changed the
/// password).
class AuthProvider extends ChangeNotifier {
  AuthProvider({required this.store, required this.api, required this.login}) {
    client.onUnauthorized = _onUnauthorized;
  }

  /// Old (JWT) installs kept a token here; removed on start.
  static const _oldTokenKey = 'session.token';
  static const _userKey = 'session.user';
  static const _deptKey = 'login.department';
  static const _actingKey = 'session.actingDepartment';

  final KeyValueStore store;
  final EduTrackApi api;
  final LoginService login;

  ApiClient get client => api.client;

  AppUser? _user;
  List<Department> _departments = const [];
  bool _needsSetup = false;
  Department? _selected;
  Department? _acting;
  String? _kickedOutMessage;
  String? _serverError;

  AppUser? get currentUser => _user;
  bool get isLoggedIn => _user != null;
  bool get isSuper => _user?.isSuper ?? false;
  List<Department> get departments => _departments;

  /// Brand-new server: the main admin account must be created first.
  bool get needsSetup => _needsSetup;

  /// The department chosen on the login screen (remembered on this phone).
  Department? get selectedDepartment => _selected;

  /// Main admin: the department they opened, or null on the overview.
  Department? get actingDepartment => _acting;

  /// The department whose data the app shows now.
  Department? get activeDepartment => _acting ?? _user?.department;

  /// Changes whenever the visible department data must be reloaded.
  String? get dataKey =>
      _user == null ? null : '${_user!.id}@${activeDepartment?.id}';

  Future<void> selectDepartment(Department d) async {
    _selected = d;
    await store.setString(_deptKey, jsonEncode(d.toMap()));
    notifyListeners();
  }

  /// Main admin goes back to the department list (their own department's
  /// data is used again).
  Future<void> leaveDepartment() async {
    if (_user == null) return;
    _acting = null;
    client.departmentOverride = null;
    await store.remove(_actingKey);
    notifyListeners();
  }

  /// Main admin opens a department: every request now works on it.
  Future<void> enterDepartment(Department d) async {
    if (!isSuper) return;
    _acting = d.id == _user?.departmentId ? null : d;
    client.departmentOverride = _acting?.id;
    if (_acting == null) {
      await store.remove(_actingKey);
    } else {
      await store.setString(_actingKey, jsonEncode(_acting!.toMap()));
    }
    notifyListeners();
  }

  /// Set when the server could not be reached during [init].
  String? get serverError => _serverError;

  /// Set when the user was logged out because access was removed.
  String? takeKickedOutMessage() {
    final m = _kickedOutMessage;
    _kickedOutMessage = null;
    return m;
  }

  /// App start: restore the saved login, then ask the server for the
  /// department list and refresh the user. If the server can't be reached
  /// a saved login still works offline.
  Future<void> init() async {
    await store.remove(_oldTokenKey);
    final saved = store.getString(_userKey);
    if (saved != null && !login.hasSession) {
      // Saved from before Firebase, or signed out: log in again.
      await store.remove(_userKey);
      await store.remove(_actingKey);
    } else if (saved != null) {
      client.tokenProvider = login.idToken;
      _user = AppUser.fromMap(jsonDecode(saved) as Map<String, dynamic>);
      // The main admin no longer opens departments (older versions did).
      await store.remove(_actingKey);
    }
    final dept = store.getString(_deptKey);
    if (dept != null) {
      _selected = Department.fromMap(jsonDecode(dept) as Map<String, dynamic>);
    }
    await refreshStatus();
    if (_user != null) {
      try {
        final fresh = await api.me();
        await _saveUser(fresh);
      } on NetworkException {
        // Offline: keep the saved user.
      } on ApiException {
        // 401 is handled by _onUnauthorized.
      }
    }
    notifyListeners();
  }

  /// Reloads the department list. Returns false if the server is down.
  Future<bool> refreshStatus() async {
    try {
      final status = await api.status();
      _departments = status.departments;
      _needsSetup = status.needsSetup;
      // Keep the remembered department fresh (renamed / deleted).
      if (_selected != null) {
        _selected = _departments
            .where((d) => d.id == _selected!.id)
            .firstOrNull;
        if (_selected == null) await store.remove(_deptKey);
      }
      // A department the main admin had open may have been deleted.
      if (_acting != null && !_departments.any((d) => d.id == _acting!.id)) {
        _acting = null;
        client.departmentOverride = null;
        await store.remove(_actingKey);
      }
      if (_selected == null && _departments.length == 1) {
        _selected = _departments.first;
      }
      _serverError = null;
      return true;
    } on AppException catch (e) {
      _serverError = e.message;
      return false;
    } finally {
      notifyListeners();
    }
  }

  /// Firebase sign-in, then the server checks role + department.
  /// Without [role] the server's role for this account is used.
  /// An account made before Firebase is moved over on its first login.
  Future<AppUser> signIn({
    required String email,
    required String password,
    UserRole? role,
  }) async {
    try {
      await login.signIn(email, password);
    } on LoginException catch (e) {
      if (!e.maybeOldAccount) rethrow;
      try {
        await api.migrate(email, password);
      } on ApiException catch (m) {
        if (m.statusCode == 401) throw e; // really a wrong email/password
        rethrow;
      }
      await login.signIn(email, password);
    }
    // Without a role the account's own department is used, so nothing
    // has to be chosen before logging in.
    return _openSession(
      role: role,
      departmentId: role == null ? null : _selected?.id,
    );
  }

  /// "Continue with Google". Returns null when the user closed the Google
  /// account picker. A student without an account gets one in the chosen
  /// department. On a brand-new server ([needsSetup]) the first Google
  /// admin becomes the main admin; after that, teachers and admins must
  /// have been added by the admin.
  /// Without [role] (login page) the server's role is used; a Google login
  /// with no account yet gets a student account. A new student joins
  /// [department] (may be null: no department, can still explore).
  Future<AppUser?> signInWithGoogle({
    UserRole? role,
    Department? department,
  }) async {
    final dept = role == UserRole.student || role == null
        ? department
        : _selected ?? _departments.firstOrNull;
    // Login page (no role): anyone may sign up, so a Google login without
    // an account gets a read-only one. Existing accounts (admin, teacher)
    // are just linked by the server, never changed.
    final makesAccount =
        role == null ||
        role == UserRole.student ||
        (role == UserRole.admin && _needsSetup);
    // A student may sign up without a department; the main admin needs one.
    if (role == UserRole.admin && makesAccount && dept == null) {
      throw const ValidationException('Choose your department first.');
    }
    if (!await login.signInWithGoogle()) return null;
    if (makesAccount) {
      client.tokenProvider = login.idToken;
      try {
        await api.googleAccount(
          role: role ?? UserRole.student,
          departmentId: dept?.id,
        );
      } catch (_) {
        client.tokenProvider = null;
        await login.signOut();
        rethrow;
      }
    }
    final user = await _openSession(
      role: role,
      departmentId: role == UserRole.admin ? dept?.id : null,
    );
    if (_needsSetup) await refreshStatus();
    return user;
  }

  Future<AppUser> registerStudent({
    required String name,
    required String email,
    required String password,
    int? departmentId,
  }) async {
    await api.registerStudent(
      name: name,
      email: email,
      password: password,
      departmentId: departmentId,
    );
    await login.signIn(email, password);
    return _openSession(role: UserRole.student, departmentId: departmentId);
  }

  /// First-time setup: creates the university's main admin and logs in.
  Future<void> createFirstAdmin({
    required String name,
    required String email,
    required String password,
    required int departmentId,
  }) async {
    await api.setupAdmin(
      name: name,
      email: email,
      password: password,
      departmentId: departmentId,
    );
    await login.signIn(email, password);
    await _openSession(role: UserRole.admin, departmentId: departmentId);
    await refreshStatus();
  }

  /// Asks the server for the latest account (e.g. accepted meanwhile).
  /// False when the server can't be reached.
  Future<bool> reloadUser() async {
    if (_user == null) return false;
    try {
      await _saveUser(await api.me());
      return true;
    } on AppException {
      return false;
    }
  }

  /// Through Firebase: checks the current password first.
  Future<void> changePassword(String current, String next) =>
      login.changePassword(current, next);

  Future<void> logout() async {
    // End the Firebase login first, so nothing can use it meanwhile.
    final signOut = login.signOut();
    _user = null;
    _acting = null;
    client.tokenProvider = null;
    client.departmentOverride = null;
    await store.remove(_userKey);
    await store.remove(_actingKey);
    notifyListeners();
    try {
      await signOut;
    } catch (_) {
      // Signed out locally anyway.
    }
  }

  /// After Firebase sign-in: the server confirms role + department.
  /// If it refuses, the Firebase login is ended again.
  Future<AppUser> _openSession({UserRole? role, int? departmentId}) async {
    final provider = login.idToken;
    client.tokenProvider = provider;
    final AppUser user;
    try {
      user = await api.session(role: role, departmentId: departmentId);
    } catch (_) {
      if (identical(client.tokenProvider, provider)) {
        client.tokenProvider = null;
      }
      await login.signOut();
      rethrow;
    }
    if (user.id != _user?.id) {
      _acting = null;
      client.departmentOverride = null;
      await store.remove(_actingKey);
    }
    final home = user.department;
    if (home != null && !user.isSuper) await selectDepartment(home);
    await _saveUser(user);
    return user;
  }

  Future<void> _saveUser(AppUser user) async {
    _user = user;
    await store.setString(_userKey, jsonEncode(user.toMap()));
    notifyListeners();
  }

  void _onUnauthorized(String message) {
    if (_user == null) return;
    _kickedOutMessage = message;
    logout();
  }
}
