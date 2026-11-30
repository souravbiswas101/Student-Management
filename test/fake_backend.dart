import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:student_management_app/core/services/api_client.dart';

import 'fixtures.dart';

class _Account {
  _Account(this.user, this.password);

  final Map<String, dynamic> user;
  final String password;
  bool active = true;
}

/// A tiny stand-in for the Node backend: login with role check, JWT-like
/// tokens, read-only lists. Good enough to test the app's HTTP side.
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
  }

  static const department = {
    'id': 1,
    'code': 'PSY',
    'name': Fixtures.dept,
    'faculty': 'Faculty of Life Science',
  };

  final _accounts = <String, _Account>{};
  final _tokens = <String, String>{};
  final requests = <http.Request>[];
  bool offline = false;
  int _next = 0;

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

  /// Admin turns the account off: its tokens stop working.
  void revoke(String email) => _accounts[email]!.active = false;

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
        'needsSetup': false,
        'departments': [
          {...department, 'hasAdmin': true},
        ],
      });
    }
    if (req.method == 'POST' && path == '/auth/login') {
      final acc = _accounts[(body['email'] as String).toLowerCase()];
      if (acc == null || acc.password != body['password']) {
        return _error(401, 'Wrong email or password.');
      }
      if (acc.user['role'] != body['role']) {
        return _error(403, 'This is not a ${body['role']} account.');
      }
      if (!acc.active) return _error(403, 'Your access is disabled.');
      final token = 'jwt-${_next++}';
      _tokens[token] = acc.user['email'] as String;
      return _json({'token': token, 'user': acc.user});
    }

    // Everything else needs a valid token.
    final auth = req.headers['Authorization'] ?? '';
    final email = _tokens[auth.replaceFirst('Bearer ', '')];
    final acc = email == null ? null : _accounts[email];
    if (acc == null) return _error(401, 'Please log in.');
    if (!acc.active) {
      return _error(401, 'Your access is disabled. Please contact the admin.');
    }

    if (req.method == 'GET') {
      switch (path) {
        case '/auth/me':
          return _json(acc.user);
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
    return _error(404, 'Not found.');
  }
}
