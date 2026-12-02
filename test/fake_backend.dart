import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:student_management_app/core/services/api_client.dart';
import 'package:student_management_app/core/services/login_service.dart';

import 'fixtures.dart';

class _Account {
  _Account(this.user, this.password);

  final Map<String, dynamic> user;
  final String password;
  bool active = true;
}

/// A tiny stand-in for the Node backend plus Firebase login ([login]):
/// sign-in, role check in /auth/session, read-only lists. Good enough to
/// test the app's HTTP side.
class FakeBackend {
  FakeBackend() {
    _add('usr-admin', 'Main Admin', 'admin@psy.edu', 'admin', 'secret1');
    _add(
      'usr-t1',
      'Dr. Rahima Khatun',
      'rahima@psy.edu',
      'teacher',
      'teach123',
      teacherId: 'tch-1',
    );
    _add('usr-s1', 'Sadia Islam', 'sadia@psy.edu', 'student', 'study12');
    // The university's main admin: no department of their own.
    _accounts['owner@uni.edu'] = _Account({
      'id': 'usr-owner',
      'name': 'Owner Biswas',
      'email': 'owner@uni.edu',
      'role': 'admin',
      'isActive': true,
      'isSuper': true,
      'departmentId': null,
    }, 'owner12');
  }

  /// Departments the main admin can add / edit / delete.
  final departments = <Map<String, dynamic>>[
    {...department},
  ];
  int _nextDept = 2;

  static const department = {
    'id': 1,
    'code': 'PSY',
    'name': Fixtures.dept,
    'faculty': 'Faculty of Life Science',
  };

  final _accounts = <String, _Account>{};

  /// Email of the Google account the next "Continue with Google" picks
  /// (null = the user closes the picker).
  String? googleEmail;
  final _tokens = <String, String>{};
  final requests = <http.Request>[];
  bool offline = false;

  /// No admin yet (first-time setup).
  bool needsSetup = false;
  int _next = 0;

  /// The phone's Firebase login, talking to this fake.
  late final FakeLogin login = FakeLogin(this);

  ApiClient client() =>
      ApiClient(baseUrl: 'http://test/api', httpClient: MockClient(_handle));

  void _add(
    String id,
    String name,
    String email,
    String role,
    String password, {
    String? teacherId,
  }) {
    _accounts[email] = _Account({
      'id': id,
      'name': name,
      'email': email,
      'role': role,
      'isActive': true,
      'teacherId': teacherId,
      'departmentId': 1,
      'department': department,
    }, password);
  }

  String? accountRole(String email) =>
      _accounts[email]?.user['role'] as String?;

  /// Admin turns the account off: its tokens stop working.
  void revoke(String email) => _accounts[email]!.active = false;

  /// What the main admin's "Accept" does.
  void approve(String email) => _accounts[email]!.user['isApproved'] = true;

  bool? isApproved(String email) =>
      _accounts[email]?.user['isApproved'] as bool? ?? true;

  http.Response _json(Object? body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json'},
  );

  http.Response _error(int status, String message) =>
      _json({'error': message}, status);

  Future<http.Response> _handle(http.Request req) async {
    if (offline) throw http.ClientException('offline');
    requests.add(req);
    final path = req.url.path.replaceFirst('/api', '');
    final body = req.body.isEmpty
        ? const <String, dynamic>{}
        : jsonDecode(req.body) as Map<String, dynamic>;

    if (req.method == 'GET' && path == '/auth/status') {
      return _json({
        'needsSetup': needsSetup,
        'departments': [
          for (final d in departments) {...d, 'hasAdmin': true},
        ],
      });
    }
    if (req.method == 'POST' && path == '/auth/migrate') {
      return _error(401, 'Wrong email or password.');
    }
    if (req.method == 'POST' && path == '/auth/register') {
      // Department optional, like the real server.
      final email = (body['email'] as String).toLowerCase();
      final id = 'usr-r${_next++}';
      _accounts[email] = _Account({
        'id': id,
        'name': body['name'],
        'email': email,
        'role': 'student',
        'isActive': true,
        // Waits for the main admin, like the real server.
        'isApproved': false,
        'createdAt': DateTime(2026, 12, 2).millisecondsSinceEpoch,
        'departmentId': body['departmentId'],
        if (body['departmentId'] != null) 'department': department,
      }, body['password'] as String);
      return _json({'user': _accounts[email]!.user}, 201);
    }

    // Everything else needs a valid token.
    final auth = req.headers['Authorization'] ?? '';
    final email = _tokens[auth.replaceFirst('Bearer ', '')];
    final acc = email == null ? null : _accounts[email];
    if (acc == null) return _error(401, 'Please log in.');
    if (!acc.active) {
      return _error(401, 'Your access is disabled. Please contact the admin.');
    }

    if (req.method == 'POST' && path == '/auth/google') {
      if (body['role'] == 'admin' && needsSetup) {
        acc.user['role'] = 'admin';
        needsSetup = false;
      }
      return _json({'user': acc.user});
    }

    if (req.method == 'POST' && path == '/auth/session') {
      if (body['role'] != null && acc.user['role'] != body['role']) {
        return _error(403, 'This is not a ${body['role']} account.');
      }
      return _json({'user': acc.user});
    }

    if (req.method == 'GET' && path == '/explore/search') {
      final q = (req.url.queryParameters['q'] ?? '').trim().toLowerCase();
      final depts = [
        for (final d in departments)
          d['id'] == 1
              ? {...d, 'courses': Fixtures.courses.length, 'teachers': 2}
              : d,
      ];
      if (q.isEmpty) {
        return _json({'query': '', 'departments': depts, 'courses': []});
      }
      final qCode = q.replaceAll(' ', '');
      return _json({
        'query': q,
        'departments': depts
            .where((d) => '${d['name']} ${d['code']}'.toLowerCase().contains(q))
            .toList(),
        'courses': [
          for (final c in Fixtures.courses)
            if (c.code.toLowerCase().replaceAll(' ', '').contains(qCode) ||
                c.title.toLowerCase().contains(q))
              {
                'department': department,
                'course': c.toMap(),
                'classes': Fixtures.schedules
                    .where((x) => x.courseCode == c.code)
                    .map((x) => x.toMap())
                    .toList(),
                'teachers': Fixtures.teachers.map((t) => t.toMap()).toList(),
                'exams': Fixtures.exams
                    .where((e) => e.courseCode == c.code)
                    .map((e) => e.toMap())
                    .toList(),
              },
        ],
      });
    }
    if (req.method == 'GET' && path == '/explore/departments/1') {
      return _json({
        'department': department,
        'courses': Fixtures.courses.map((c) => c.toMap()).toList(),
        'teachers': Fixtures.teachers.map((t) => t.toMap()).toList(),
        'schedules': Fixtures.schedules.map((x) => x.toMap()).toList(),
        'exams': Fixtures.exams.map((e) => e.toMap()).toList(),
      });
    }

    if (req.method == 'GET' && path == '/auth/me') return _json(acc.user);
    if (acc.user['isApproved'] == false) {
      return _error(
        403,
        'Your account is waiting for approval by the main admin.',
      );
    }
    if (path.startsWith('/accounts')) {
      if (acc.user['isSuper'] != true) {
        return _error(403, 'Only the main admin can do this.');
      }
      final parts = path.split('/'); // ['', 'accounts', id, 'approve']
      if (req.method == 'GET') {
        final status = req.url.queryParameters['status'];
        return _json([
          for (final a in _accounts.values)
            if (a.user['isSuper'] != true &&
                (status == null ||
                    (status == 'pending') == (a.user['isApproved'] == false)))
              a.user,
        ]);
      }
      final a = _accounts.values
          .where((x) => x.user['id'] == parts[2])
          .firstOrNull;
      if (a == null) return _error(404, 'Account not found.');
      if (req.method == 'POST') {
        a.user['isApproved'] = true;
        return _json(a.user);
      }
      if (req.method == 'DELETE') {
        _accounts.remove(a.user['email']);
        return http.Response('', 204);
      }
    }

    if (req.method == 'GET') {
      switch (path) {
        case '/teachers':
          return _json(Fixtures.teachers.map((t) => t.toMap()).toList());
        case '/courses':
          return _json(Fixtures.courses.map((c) => c.toMap()).toList());
        case '/schedules':
          return _json(Fixtures.schedules.map((s) => s.toMap()).toList());
        case '/exams':
          return _json(Fixtures.exams.map((e) => e.toMap()).toList());
        case '/users':
          if (acc.user['role'] != 'admin') return _error(403, 'No permission.');
          return _json(_accounts.values.map((a) => a.user).toList());
      }
    }
    if (acc.user['role'] != 'admin') {
      return _error(403, 'You do not have permission to do this.');
    }
    if (path.startsWith('/departments')) {
      if (acc.user['isSuper'] != true) {
        return _error(403, 'Only the main admin can do this.');
      }
      final parts = path.split('/'); // ['', 'departments', id, 'admins', …]
      if (parts.length >= 4 && parts[3] == 'admins') {
        final deptId = int.parse(parts[2]);
        List<Map<String, dynamic>> admins() => [
          for (final a in _accounts.values)
            if (a.user['role'] == 'admin' &&
                a.user['departmentId'] == deptId &&
                a.user['isSuper'] != true)
              a.user,
        ];
        if (req.method == 'GET') return _json(admins());
        if (req.method == 'POST') {
          final email = (body['email'] as String).toLowerCase();
          final existing = _accounts[email];
          if (existing != null) {
            existing.user['role'] = 'admin';
            existing.user['departmentId'] = deptId;
            existing.user['isApproved'] = true;
            return _json(existing.user);
          }
          if (body['password'] == null) {
            return _error(400, 'Password is required.');
          }
          _add(
            'usr-a${_next++}',
            body['name'] as String,
            email,
            'admin',
            body['password'] as String,
          );
          _accounts[email]!.user['departmentId'] = deptId;
          return _json(_accounts[email]!.user, 201);
        }
        if (req.method == 'DELETE') {
          final a = _accounts.values.firstWhere(
            (x) => x.user['id'] == parts[4],
          );
          a.user['role'] = 'student';
          return http.Response('', 204);
        }
      }
      final id = int.tryParse(path.split('/').last);
      final i = departments.indexWhere((d) => d['id'] == id);
      if (req.method == 'GET' && path == '/departments') {
        return _json([
          for (final d in departments)
            () {
              final names = [
                for (final a in _accounts.values)
                  if (a.user['role'] == 'admin' &&
                      a.user['departmentId'] == d['id'] &&
                      a.user['isSuper'] != true)
                    a.user['name'] as String,
              ];
              return {
                ...d,
                'adminNames': names,
                'admins': names.length,
                'hasAdmin': names.isNotEmpty,
              };
            }(),
        ]);
      }
      if (req.method == 'POST' && path == '/departments') {
        final d = {
          'id': _nextDept++,
          'code': (body['code'] as String).toUpperCase(),
          'name': body['name'],
          'faculty': body['faculty'] ?? '',
        };
        departments.add(d);
        return _json(d, 201);
      }
      if (i < 0) return _error(404, 'Department not found.');
      if (req.method == 'PUT') {
        departments[i] = {
          'id': id,
          'code': (body['code'] as String).toUpperCase(),
          'name': body['name'],
          'faculty': body['faculty'] ?? '',
        };
        return _json(departments[i]);
      }
      if (req.method == 'DELETE') {
        departments.removeAt(i);
        return http.Response('', 204);
      }
    }
    return _error(404, 'Not found.');
  }
}

/// Stand-in for Firebase sign-in: issues tokens the [FakeBackend] accepts.
class FakeLogin implements LoginService {
  FakeLogin(this._server);

  final FakeBackend _server;
  String? token;

  @override
  bool get hasSession => token != null;

  @override
  Future<void> signIn(String email, String password) async {
    final acc = _server._accounts[email.trim().toLowerCase()];
    if (acc == null || acc.password != password) {
      throw const LoginException(
        'invalid-credential',
        'Wrong email or password.',
      );
    }
    if (!acc.active) {
      throw const LoginException('user-disabled', 'Your access is disabled.');
    }
    token = 'fb-${_server._next++}';
    _server._tokens[token!] = acc.user['email'] as String;
  }

  @override
  Future<bool> signInWithGoogle() async {
    final email = _server.googleEmail;
    if (email == null) return false;
    // Like Firebase + POST /auth/google: an unknown Google user becomes a
    // student (the server decides; teachers/admins must exist).
    _server._accounts.putIfAbsent(
      email,
      () => _Account({
        'id': 'usr-g${_server._next}',
        'name': 'Google User',
        'email': email,
        'role': 'student',
        'isActive': true,
        'teacherId': null,
        'departmentId': 1,
        'department': FakeBackend.department,
      }, ''),
    );
    token = 'fb-${_server._next++}';
    _server._tokens[token!] = email;
    return true;
  }

  @override
  Future<String?> idToken() async => token;

  @override
  Future<void> signOut() async => token = null;

  @override
  Future<void> changePassword(String current, String next) async {}
}
