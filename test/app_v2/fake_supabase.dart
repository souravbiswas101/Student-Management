/// A tiny in-memory stand-in for Supabase's REST API, so widget tests run
/// the real repositories (URLs, filters, error mapping) without a server.
library;

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:student_management_app/data/supabase/repositories/repositories.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class FakeDepartment {
  FakeDepartment({
    required this.id,
    required this.name,
    required this.code,
    this.description,
    this.students = 0,
    this.labAdmins = const [],
    this.teachers = 0,
    this.courses = 0,
    this.routines = 0,
    this.notices = 0,
  });

  final String id;
  String name;
  String code;
  String? description;
  int students;
  List<({String id, String name, String email})> labAdmins;
  int teachers;
  int courses;
  int routines;
  int notices;

  bool get hasData =>
      students + labAdmins.length + teachers + courses + routines + notices > 0;

  Map<String, dynamic> get row => {
    'id': id,
    'name': name,
    'code': code,
    'description': description,
  };

  Map<String, dynamic> get overview => {
    ...row,
    'student_count': students,
    'lab_admins': [
      for (final a in labAdmins) {'id': a.id, 'name': a.name, 'email': a.email},
    ],
    'teacher_count': teachers,
    'course_count': courses,
    'routine_count': routines,
    'notice_count': notices,
  };
}

class FakeSupabase {
  FakeSupabase({List<FakeDepartment>? departments})
    : departments = departments ?? sampleDepartments();

  final List<FakeDepartment> departments;
  final requests = <http.Request>[];

  /// Plain tables for GET queries (semesters, courses, teachers, ...).
  final tables = <String, List<Map<String, dynamic>>>{};

  /// Answer of rpc/student_overview.
  Map<String, dynamic>? studentOverview;

  /// Every request fails like a phone without internet.
  bool offline = false;

  /// Departments the signed-in user may manage (course_overview's
  /// can_manage, and whether drafts are included).
  final managedDepartments = <String>{};

  /// Published exam duties per teacher id (rows as teacher_overview returns).
  final duties = <String, List<Map<String, dynamic>>>{};

  /// The next write to a table fails like the database would, e.g.
  /// `rejectNext['routine_entries'] = ('23P01', 'Room 301 is already …')`.
  final rejectNext = <String, (String, String)>{};

  /// Files "uploaded" to storage: 'bucket/path' → bytes.
  final files = <String, List<int>>{};

  int _ids = 1;

  int callsTo(String path) =>
      requests.where((r) => r.url.path.endsWith(path)).length;
  int _nextId = 1;

  /// Students without a department are counted in stats only.
  int studentsWithoutDepartment = 0;

  static List<FakeDepartment> sampleDepartments() => [
    FakeDepartment(
      id: 'd-bba',
      name: 'Business Administration',
      code: 'BBA',
      students: 120,
      teachers: 10,
      courses: 38,
    ),
    FakeDepartment(
      id: 'd-cse',
      name: 'Computer Science and Engineering',
      code: 'CSE',
      students: 412,
      labAdmins: [
        (id: 'u-lab', name: 'Nusrat Jahan', email: 'labadmin.cse@example.edu'),
      ],
      teachers: 10,
      courses: 46,
      routines: 2,
      notices: 2,
    ),
    FakeDepartment(
      id: 'd-eee',
      name: 'Electrical and Electronic Engineering',
      code: 'EEE',
      students: 0,
    ),
  ];

  SupabaseRepositories repos() => SupabaseRepositories(
    SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((r) async {
        requests.add(r);
        if (offline) throw http.ClientException('Network is unreachable');
        final res = r.url.path.startsWith('/storage/')
            ? _storage(r)
            : r.method == 'GET'
            ? _select(r)
            : _handle(r);
        return http.Response.bytes(
          res.bodyBytes,
          res.statusCode,
          headers: {'content-type': 'application/json'},
          request: r,
        );
      }),
    ),
  );

  FakeDepartment? _byId(http.Request r) {
    final id = r.url.queryParameters['id']?.replaceFirst('eq.', '');
    final found = departments.where((d) => d.id == id);
    return found.isEmpty ? null : found.first;
  }

  http.Response _json(Object body, [int status = 200]) =>
      http.Response(jsonEncode(body), status);

  http.Response _rows(http.Request r, List<Map<String, dynamic>> rows) {
    final single =
        (r.headers['Accept'] ?? '').contains('vnd.pgrst.object') &&
        rows.length == 1;
    return _json(single ? rows.single : rows);
  }

  http.Response _handle(http.Request r) {
    final path = r.url.path.replaceFirst('/rest/v1/', '');
    final sorted = [...departments]..sort((a, b) => a.name.compareTo(b.name));

    switch ((r.method, path)) {
      case ('POST', 'rpc/department_overview'):
        final one = r.url.queryParameters.containsKey('id') ? _byId(r) : null;
        if (r.url.queryParameters.containsKey('id')) {
          return _json([if (one != null) one.overview]);
        }
        return _json([for (final d in sorted) d.overview]);

      case ('POST', 'rpc/student_overview'):
        return http.Response(jsonEncode(studentOverview), 200);

      case ('POST', 'rpc/search_catalog'):
        final body = jsonDecode(r.body) as Map<String, dynamic>;
        return _json(_search(body['p_query'] as String));

      case ('POST', 'rpc/course_overview'):
        final body = jsonDecode(r.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode(_course(body['p_course'] as String)),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );

      case ('POST', 'rpc/teacher_overview'):
        final body = jsonDecode(r.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode(_teacher(body['p_teacher'] as String)),
          200,
        );

      case ('POST', 'rpc/university_stats'):
        return _json([
          {
            'department_count': departments.length,
            'student_count':
                departments.fold<int>(0, (n, d) => n + d.students) +
                studentsWithoutDepartment,
            'lab_admin_count': departments.fold<int>(
              0,
              (n, d) => n + d.labAdmins.length,
            ),
            'departments_without_lab_admin': departments
                .where((d) => d.labAdmins.isEmpty)
                .length,
          },
        ]);

      case ('POST', 'departments'):
        final body = jsonDecode(r.body) as Map<String, dynamic>;
        if (departments.any((d) => d.code == body['code'])) {
          return _json({
            'code': '23505',
            'message': 'duplicate key value violates unique constraint',
          }, 409);
        }
        final d = FakeDepartment(
          id: 'd-new-${_nextId++}',
          name: body['name'] as String,
          code: body['code'] as String,
          description: body['description'] as String?,
        );
        departments.add(d);
        return _rows(r, [d.row]);

      case ('PATCH', 'departments'):
        final d = _byId(r);
        if (d == null) return _json([]);
        final body = jsonDecode(r.body) as Map<String, dynamic>;
        if (departments.any((o) => o != d && o.code == body['code'])) {
          return _json({'code': '23505', 'message': 'duplicate key'}, 409);
        }
        d
          ..name = body['name'] as String
          ..code = body['code'] as String
          ..description = body['description'] as String?;
        return _json([d.row]);

      case ('DELETE', 'departments'):
        final d = _byId(r);
        if (d == null) return _json([]);
        if (d.hasData) {
          return _json({
            'code': 'P0001',
            'message':
                'Can\'t delete ${d.code}: it still has data. '
                'Move or remove them first.',
          }, 400);
        }
        departments.remove(d);
        return _json([d.row]);
    }
    if (!path.startsWith('rpc/')) return _write(r, path);
    return _json({'code': 'PGRST404', 'message': 'not found: $path'}, 404);
  }
}

extension on FakeSupabase {
  /// Minimal PostgREST GET: eq / is / not.is / lte / in filters, `or`,
  /// order, limit, and the two inner joins the app uses.
  http.Response _select(http.Request r) {
    final table = r.url.path.replaceFirst('/rest/v1/', '');
    final q = r.url.queryParameters;
    var rows = [
      for (final row
          in table == 'departments'
              ? [for (final d in departments) d.row]
              : (tables[table] ?? const <Map<String, dynamic>>[]))
        Map<String, dynamic>.of(row),
    ];

    final select = q['select'] ?? '*';
    if (table == 'courses' && select.contains('semesters!inner')) {
      final sems = {for (final s in tables['semesters'] ?? []) s['id']: s};
      for (final c in rows) {
        c['semesters'] = {
          'department_id': sems[c['semester_id']]?['department_id'],
        };
      }
    }
    if (table == 'routine_entries' && select.contains('routines!inner')) {
      final routines = {for (final x in tables['routines'] ?? []) x['id']: x};
      for (final e in rows) {
        final x = routines[e['routine_id']];
        e['routines'] = {'type': x?['type'], 'session_id': x?['session_id']};
      }
    }

    Object? valueAt(Map<String, dynamic> row, String path) {
      Object? v = row;
      for (final part in path.split('.')) {
        v = v is Map ? v[part] : null;
      }
      return v;
    }

    bool test(Map<String, dynamic> row, String column, String op) {
      final v = valueAt(row, column);
      if (op == 'is.null') return v == null;
      if (op == 'not.is.null') return v != null;
      if (op.startsWith('eq.')) return '$v' == op.substring(3);
      if (op.startsWith('lte.')) {
        return v != null && '$v'.compareTo(op.substring(4)) <= 0;
      }
      if (op.startsWith('in.(')) {
        final items = op.substring(4, op.length - 1).split(',');
        return items.contains('$v');
      }
      throw UnsupportedError('filter $column=$op');
    }

    const skip = {'select', 'order', 'limit', 'offset', 'or'};
    for (final key in q.keys.where((k) => !skip.contains(k))) {
      rows = rows.where((row) => test(row, key, q[key]!)).toList();
    }
    final or = q['or'];
    if (or != null) {
      final parts = or.substring(1, or.length - 1).split(',');
      rows = rows.where((row) {
        return parts.any((p) {
          final dot = p.indexOf('.');
          return test(row, p.substring(0, dot), p.substring(dot + 1));
        });
      }).toList();
    }

    final order = q['order'];
    if (order != null) {
      final keys = [
        for (final o in order.split(','))
          (o.split('.')[0], o.split('.')[1] == 'asc'),
      ];
      rows.sort((a, b) {
        for (final (col, asc) in keys) {
          final x = a[col], y = b[col];
          if (x == y) continue;
          if (x == null) return 1;
          if (y == null) return -1;
          final c = x is bool
              ? (x ? 1 : 0).compareTo(y as bool ? 1 : 0)
              : (x as Comparable).compareTo(y);
          return asc ? c : -c;
        }
        return 0;
      });
    }
    final limit = int.tryParse(q['limit'] ?? '');
    if (limit != null && rows.length > limit) rows = rows.sublist(0, limit);
    return _json(rows);
  }
}

extension on FakeSupabase {
  Map<String, dynamic>? _deptOf(String id) {
    final d = departments.where((d) => d.id == id);
    return d.isEmpty ? null : d.first.row;
  }

  Map<String, dynamic>? _semester(String id) =>
      (tables['semesters'] ?? []).where((s) => s['id'] == id).firstOrNull;

  Map<String, dynamic> _courseHit(Map<String, dynamic> c) {
    final sem = _semester(c['semester_id'] as String)!;
    return {
      'id': c['id'],
      'code': c['code'],
      'title': c['title'],
      'semester_number': sem['number'],
      'department_id': sem['department_id'],
      'department_code': _deptOf(sem['department_id'] as String)?['code'],
    };
  }

  /// Same rules as search_catalog(): contains, case-insensitive, course
  /// codes also without spaces, at least 2 characters.
  Map<String, dynamic> _search(String raw) {
    final q = raw.trim().toLowerCase();
    if (q.length < 2) {
      return {'teachers': [], 'courses': [], 'departments': []};
    }
    bool has(Object? v) => '$v'.toLowerCase().contains(q);
    bool compact(Object? v) => '$v'
        .replaceAll(RegExp(r'[\s-]+'), '')
        .toLowerCase()
        .contains(q.replaceAll(RegExp(r'[\s-]+'), ''));
    return {
      'teachers': [
        for (final t in tables['teachers'] ?? [])
          if (has(t['name']))
            {
              'id': t['id'],
              'name': t['name'],
              'designation': t['designation'],
              'department_id': t['department_id'],
              'department_code': _deptOf(t['department_id'] as String)?['code'],
            },
      ],
      'courses': [
        for (final c in tables['courses'] ?? [])
          if (has(c['code']) || compact(c['code']) || has(c['title']))
            _courseHit(c),
      ],
      'departments': [
        for (final d in departments)
          if (has(d.name) || has(d.code)) d.row,
      ],
    };
  }

  Map<String, dynamic>? _teacher(String id) {
    final t = (tables['teachers'] ?? []).where((t) => t['id'] == id);
    if (t.isEmpty) return null;
    final teacher = t.first;
    final dept = _deptOf(teacher['department_id'] as String);
    final session = (tables['academic_sessions'] ?? [])
        .where((s) => s['is_current'] == true)
        .firstOrNull;
    final courseIds = [
      for (final a in tables['course_assignments'] ?? [])
        if (a['teacher_id'] == id && a['session_id'] == session?['id'])
          a['course_id'],
    ];
    return {
      'teacher': teacher,
      'department_code': dept?['code'],
      'department_name': dept?['name'],
      'session': session?['name'],
      'courses': [
        for (final c in tables['courses'] ?? [])
          if (courseIds.contains(c['id'])) _courseHit(c),
      ],
      'classes': [
        for (final e in tables['routine_entries'] ?? [])
          if (courseIds.contains(e['course_id']) && e['day_of_week'] != null)
            if (_routine(e['routine_id'] as String)
                case {'is_published': true, 'session_id': final sid}
                when sid == session?['id'])
              {
                'day_of_week': e['day_of_week'],
                'start_time': e['start_time'],
                'end_time': e['end_time'],
                'room': e['room'],
                'course_code': _courseRow(e['course_id'] as String)?['code'],
                'course_title': _courseRow(e['course_id'] as String)?['title'],
                'course_type': 'theory',
              },
      ],
      'duties': duties[id] ?? [],
    };
  }

  Map<String, dynamic>? _routine(String id) =>
      (tables['routines'] ?? []).where((x) => x['id'] == id).firstOrNull;

  Map<String, dynamic>? _courseRow(String id) =>
      (tables['courses'] ?? []).where((x) => x['id'] == id).firstOrNull;

  /// Same shape and rules as course_overview().
  Map<String, dynamic>? _course(String id) {
    final c = _courseRow(id);
    if (c == null) return null;
    final sem = _semester(c['semester_id'] as String)!;
    final deptId = sem['department_id'] as String;
    final dept = _deptOf(deptId);
    final session = (tables['academic_sessions'] ?? [])
        .where((x) => x['is_current'] == true)
        .firstOrNull;
    final manage = managedDepartments.contains(deptId);
    final teacherIds = [
      for (final a in tables['course_assignments'] ?? [])
        if (a['course_id'] == id && a['session_id'] == session?['id'])
          a['teacher_id'],
    ];
    final entries = [
      for (final e in tables['routine_entries'] ?? [])
        if (e['course_id'] == id)
          if (_routine(e['routine_id'] as String) case final r?
              when r['session_id'] == session?['id'] &&
                  (r['is_published'] == true || manage))
            (e, r),
    ];
    final syl = (tables['syllabus'] ?? [])
        .where((x) => x['course_id'] == id)
        .firstOrNull;
    return {
      'course': {
        for (final k in [
          'id',
          'semester_id',
          'code',
          'title',
          'credit',
          'type',
        ])
          k: c[k],
      },
      'semester_number': sem['number'],
      'department': {
        'id': deptId,
        'name': dept?['name'],
        'code': dept?['code'],
      },
      'session': session?['name'],
      'can_manage': manage,
      'teachers': [
        for (final t in tables['teachers'] ?? [])
          if (teacherIds.contains(t['id']))
            {'id': t['id'], 'name': t['name'], 'designation': t['designation']},
      ],
      'classes': [
        for (final (e, r) in entries)
          if (r['type'] == 'class')
            {
              'day_of_week': e['day_of_week'],
              'start_time': e['start_time'],
              'end_time': e['end_time'],
              'room': e['room'],
              'draft': r['is_published'] != true,
            },
      ],
      'exams': [
        for (final (e, r) in entries)
          if (r['type'] != 'class')
            {
              'exam_date': e['exam_date'],
              'start_time': e['start_time'],
              'end_time': e['end_time'],
              'room': e['room'],
              'exam_type': r['type'],
              'draft': r['is_published'] != true,
            },
      ],
      'syllabus': syl == null
          ? null
          : {'content': syl['content'], 'pdf_path': syl['pdf_path']},
    };
  }
}

extension on FakeSupabase {
  static const _utf8 = {'content-type': 'application/json; charset=utf-8'};

  /// Rows whose columns equal every `col=eq.value` filter.
  bool _matches(Map<String, dynamic> row, Map<String, String> q) {
    for (final e in q.entries) {
      if (const {'select', 'on_conflict', 'columns'}.contains(e.key)) continue;
      if (!e.value.startsWith('eq.')) continue;
      if ('${row[e.key]}' != e.value.substring(3)) return false;
    }
    return true;
  }

  /// Generic insert / upsert / update / delete for tables in [tables].
  http.Response _write(http.Request r, String table) {
    final reject = rejectNext.remove(table);
    if (reject != null) {
      final status = switch (reject.$1) {
        '42501' => 403,
        '23505' => 409,
        _ => 400,
      };
      return http.Response(
        jsonEncode({'code': reject.$1, 'message': reject.$2}),
        status,
        headers: _utf8,
      );
    }
    final rows = tables.putIfAbsent(table, () => []);
    final q = r.url.queryParameters;
    final single = (r.headers['Accept'] ?? '').contains('vnd.pgrst.object');
    http.Response out(List<Map<String, dynamic>> result) => http.Response(
      jsonEncode(single && result.length == 1 ? result.single : result),
      200,
      headers: _utf8,
    );

    switch (r.method) {
      case 'POST':
        final body = jsonDecode(r.body);
        final incoming = [
          for (final b in body is List ? body : [body])
            Map<String, dynamic>.from(b as Map),
        ];
        final keys = q['on_conflict']?.split(',');
        final result = <Map<String, dynamic>>[];
        for (final row in incoming) {
          final existing = keys == null
              ? null
              : rows
                    .where((x) => keys.every((k) => '${x[k]}' == '${row[k]}'))
                    .firstOrNull;
          if (existing != null) {
            existing.addAll(row);
            result.add(existing);
            continue;
          }
          final made = {
            if (table != 'course_assignments') 'id': 'new-$table-${_ids++}',
            if (table == 'routines') 'is_published': false,
            ...row,
          };
          rows.add(made);
          result.add(made);
        }
        return out(result);
      case 'PATCH':
        final changes = Map<String, dynamic>.from(jsonDecode(r.body) as Map);
        final hit = rows.where((x) => _matches(x, q)).toList();
        for (final x in hit) {
          x.addAll(changes);
        }
        return out(hit);
      case 'DELETE':
        final hit = rows.where((x) => _matches(x, q)).toList();
        rows.removeWhere(hit.contains);
        return out(hit);
    }
    return http.Response('{}', 405);
  }

  /// Storage: upload, signed link, remove.
  http.Response _storage(http.Request r) {
    final path = r.url.path.replaceFirst('/storage/v1/', '');
    if (r.method == 'POST' && path.startsWith('object/sign/')) {
      return http.Response(jsonEncode({'signedURL': '/$path?token=test'}), 200);
    }
    if ((r.method == 'POST' || r.method == 'PUT') &&
        path.startsWith('object/')) {
      final key = path.substring('object/'.length);
      files[key] = r.bodyBytes;
      return http.Response(jsonEncode({'Key': key}), 200);
    }
    if (r.method == 'DELETE' && path.startsWith('object/')) {
      final bucket = path.substring('object/'.length);
      final prefixes = (jsonDecode(r.body) as Map)['prefixes'] as List;
      for (final p in prefixes) {
        files.remove('$bucket/$p');
      }
      return http.Response('[]', 200);
    }
    return http.Response('{}', 404);
  }
}
