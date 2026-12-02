import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:student_management_app/core/errors/app_exception.dart';
import 'package:student_management_app/data/supabase/models/models.dart';
import 'package:student_management_app/data/supabase/repositories/base_repository.dart'
    show searchTerm;
import 'package:student_management_app/data/supabase/repositories/repositories.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _cse = 'd0000000-0000-4000-8000-000000000001';
const _sem5 = '50000000-0000-4000-8000-000000000005';

/// A fake Supabase server: records requests, answers with [respond].
class _Server {
  _Server(this.respond);

  final http.Response Function(http.Request r) respond;
  final requests = <http.Request>[];

  SupabaseRepositories repos() => SupabaseRepositories(
    SupabaseClient(
      'https://example.supabase.co',
      'anon-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((r) async {
        requests.add(r);
        final res = respond(r);
        // Like the real client, attach the request to the response.
        return http.Response.bytes(
          res.bodyBytes,
          res.statusCode,
          headers: res.headers,
          request: r,
        );
      }),
    ),
  );

  Uri get last => requests.last.url;
}

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

http.Response _error(int status, String code, String message) =>
    _json({'code': code, 'message': message, 'details': null}, status);

void main() {
  group('models', () {
    test('course round-trips and numeric credit becomes double', () {
      final c = Course.fromJson({
        'id': 'c1',
        'semester_id': _sem5,
        'code': 'CSE 3101',
        'title': 'Operating Systems',
        'credit': 3,
        'type': 'theory',
        'created_at': '2026-12-02T00:00:00Z',
      });
      expect(c.credit, 3.0);
      expect(c.type, CourseType.theory);
      expect(c.toJson(), {
        'semester_id': _sem5,
        'code': 'CSE 3101',
        'title': 'Operating Systems',
        'credit': 3.0,
        'type': 'theory',
        'id': 'c1',
      });
    });

    test('unsaved rows leave id out so the database makes one', () {
      const t = Teacher(
        departmentId: _cse,
        name: 'Sadia Afrin',
        designation: 'Lecturer',
      );
      expect(t.toJson().containsKey('id'), isFalse);
    });

    test('profile reads role and never writes role or department', () {
      final p = Profile.fromJson({
        'id': 'u1',
        'name': 'Arif Hossain',
        'email': 'student.cse@example.edu',
        'role': 'lab_admin',
        'department_id': _cse,
        'student_id': null,
        'current_semester': null,
        'is_active': true,
      });
      expect(p.role, ProfileRole.labAdmin);
      expect(p.isLabAdmin, isTrue);
      expect(p.toJson().keys, isNot(contains('role')));
      expect(p.toJson().keys, isNot(contains('department_id')));
    });

    test('routine entry parses time and date columns', () {
      final e = RoutineEntry.fromJson({
        'id': 'e1',
        'routine_id': 'r1',
        'course_id': 'c1',
        'day_of_week': null,
        'exam_date': '2026-12-13',
        'start_time': '10:00:00',
        'end_time': '11:30:00',
        'room': 'Room 401',
      });
      expect(e.examDate, DateTime(2026, 12, 13));
      expect(e.startTime, const ClockTime(10, 0));
      expect(e.endTime.toDb(), '11:30');
      expect(e.toJson()['exam_date'], '2026-12-13');
      expect(e.toJson()['day_of_week'], isNull);
    });

    test('enums map database spellings both ways', () {
      for (final t in RoutineType.values) {
        expect(RoutineType.fromDb(t.db), t);
      }
      expect(RoutineType.fromDb('final'), RoutineType.finalExam);
      expect(() => ProfileRole.fromDb('teacher'), throwsFormatException);
    });

    test('notice without published_at is a draft', () {
      final n = Notice.fromJson({
        'id': 'n1',
        'department_id': null,
        'title': 'Exam schedule',
        'body': '',
        'category': 'exam',
        'is_pinned': false,
        'attachment_path': null,
        'published_at': null,
        'created_by': null,
      });
      expect(n.isDraft, isTrue);
      expect(n.departmentId, isNull);
    });
  });

  group('repositories', () {
    test('courses by semester: filter, order, parse', () async {
      final server = _Server(
        (_) => _json([
          {
            'id': 'c1',
            'semester_id': _sem5,
            'code': 'CSE 3101',
            'title': 'Operating Systems',
            'credit': 3.0,
            'type': 'theory',
          },
        ]),
      );
      final courses = await server.repos().courses.bySemester(_sem5);

      expect(courses.single.title, 'Operating Systems');
      expect(server.last.path, '/rest/v1/courses');
      expect(server.last.queryParameters['semester_id'], 'eq.$_sem5');
      expect(server.last.queryParameters['order'], 'code.asc.nullslast');
    });

    test('courses by department join through semesters', () async {
      final server = _Server((_) => _json([]));
      await server.repos().courses.byDepartment(_cse);
      expect(
        server.last.queryParameters['select'],
        '*,semesters!inner(department_id)',
      );
      expect(
        server.last.queryParameters['semesters.department_id'],
        'eq.$_cse',
      );
    });

    test('notice feed: published, own department + university-wide', () async {
      final server = _Server((_) => _json([]));
      await server.repos().notices.feed(departmentId: _cse);
      final q = server.last.queryParameters;
      expect(q['published_at'], startsWith('lte.'));
      expect(q['or'], '(department_id.is.null,department_id.eq.$_cse)');
      expect(
        q['order'],
        'is_pinned.desc.nullslast,published_at.desc.nullslast',
      );
    });

    test('update blocked by RLS (0 rows) → NotFoundException', () async {
      final server = _Server((_) => _json([]));
      await expectLater(
        server.repos().routines.setPublished('r1', true),
        throwsA(isA<NotFoundException>()),
      );
      expect(server.requests.single.method, 'PATCH');
      expect(server.last.queryParameters['id'], 'eq.r1');
    });

    test('insert rejected by RLS → friendly permission error', () async {
      final server = _Server(
        (_) => _error(
          403,
          '42501',
          'new row violates row-level security policy for table "teachers"',
        ),
      );
      await expectLater(
        server.repos().teachers.insert(
          const Teacher(departmentId: _cse, name: 'X', designation: 'Lecturer'),
        ),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'status', 403)
              .having((e) => e.message, 'message', contains('permission')),
        ),
      );
    });

    test('role change refused by the database keeps its message', () async {
      final server = _Server(
        (_) => _error(403, '42501', 'Only a central admin can change a role'),
      );
      await expectLater(
        server.repos().profiles.setRole(
          'u1',
          role: ProfileRole.labAdmin,
          departmentId: _cse,
        ),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            'Only a central admin can change a role',
          ),
        ),
      );
    });

    test('duplicate code → DuplicateException', () async {
      final server = _Server(
        (_) => _error(409, '23505', 'duplicate key value violates unique'),
      );
      await expectLater(
        server.repos().departments.insert(
          const Department(name: 'CSE again', code: 'CSE'),
        ),
        throwsA(isA<DuplicateException>()),
      );
    });

    test('course assignment upserts on the composite key', () async {
      final server = _Server(
        (_) =>
            _json({'course_id': 'c1', 'teacher_id': 't1', 'session_id': 's1'}),
      );
      await server.repos().assignments.assign(
        const CourseAssignment(
          courseId: 'c1',
          teacherId: 't1',
          sessionId: 's1',
        ),
      );
      final r = server.requests.single;
      expect(r.method, 'POST');
      expect(r.url.queryParameters['on_conflict'], 'course_id,session_id');
      expect(r.headers['Prefer'], contains('resolution=merge-duplicates'));
    });

    test('make current session calls the RPC', () async {
      final server = _Server((_) => http.Response('', 204));
      await server.repos().sessions.makeCurrent('s2');
      expect(server.last.path, '/rest/v1/rpc/set_current_session');
      expect(jsonDecode(server.requests.single.body), {'p_session_id': 's2'});
    });

    test('role arguments are checked before calling the server', () {
      final repos = _Server((_) => _json([])).repos();
      expect(
        () => repos.profiles.setRole('u1', role: ProfileRole.labAdmin),
        throwsArgumentError,
      );
      expect(
        () => repos.profiles.setRole(
          'u1',
          role: ProfileRole.centralAdmin,
          departmentId: _cse,
        ),
        throwsArgumentError,
      );
    });
  });

  test('search text cannot break out of a PostgREST filter', () {
    expect(searchTerm('  CSE, (3101)*  '), 'CSE   3101');
    expect(
      FileStore.safeFileName('Lecture Notes (v2).PDF'),
      'lecture-notes-v2.pdf',
    );
  });
}
