import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../core/errors/app_exception.dart';
import '../core/services/api_client.dart';
import '../core/services/key_value_store.dart';
import '../data/models/app_user.dart';
import '../data/models/department.dart';
import '../data/models/user_role.dart';
import '../data/services/edutrack_api.dart';

/// Who is logged in. Keeps the JWT on the phone, and logs the user out
/// as soon as the server says the token is no longer valid (Admin turned
/// access off, deleted the account, or changed the password).
class AuthProvider extends ChangeNotifier {
  AuthProvider({required this.store, required this.api}) {
    client.onUnauthorized = _onUnauthorized;
  }

  static const _tokenKey = 'session.token';
  static const _userKey = 'session.user';
  static const _deptKey = 'login.department';
  static const _actingKey = 'session.actingDepartment';

  final KeyValueStore store;
  final EduTrackApi api;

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
    final token = store.getString(_tokenKey);
    final saved = store.getString(_userKey);
    if (token != null && saved != null) {
      client.token = token;
      _user = AppUser.fromMap(jsonDecode(saved) as Map<String, dynamic>);
      final acting = store.getString(_actingKey);
      if (acting != null && _user!.isSuper) {
        _acting = Department.fromMap(
          jsonDecode(acting) as Map<String, dynamic>,
        );
        client.departmentOverride = _acting!.id;
      }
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

  Future<AppUser> login({
    required String email,
    required String password,
    required UserRole role,
  }) async {
    final session = await api.login(
      email: email,
      password: password,
      role: role,
      departmentId: _selected?.id,
    );
    await _start(session);
    return session.user;
  }

  Future<AppUser> registerStudent({
    required String name,
    required String email,
    required String password,
    required int departmentId,
  }) async {
    final session = await api.registerStudent(
      name: name,
      email: email,
      password: password,
      departmentId: departmentId,
    );
    await _start(session);
    return session.user;
  }

  /// First-time setup: creates the university's main admin and logs in.
  Future<void> createFirstAdmin({
    required String name,
    required String email,
    required String password,
    required int departmentId,
  }) async {
    final session = await api.setupAdmin(
      name: name,
      email: email,
      password: password,
      departmentId: departmentId,
    );
    await _start(session);
    await refreshStatus();
  }

  Future<void> changePassword(String current, String next) async {
    await _start(await api.changePassword(current, next));
  }

  Future<void> logout() async {
    _user = null;
    _acting = null;
    client.token = null;
    client.departmentOverride = null;
    await store.remove(_tokenKey);
    await store.remove(_userKey);
    await store.remove(_actingKey);
    notifyListeners();
  }

  Future<void> _start(AuthSession session) async {
    if (session.user.id != _user?.id) {
      _acting = null;
      client.departmentOverride = null;
      await store.remove(_actingKey);
    }
    final home = session.user.department;
    if (home != null && !session.user.isSuper) await selectDepartment(home);
    client.token = session.token;
    await store.setString(_tokenKey, session.token);
    await _saveUser(session.user);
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
