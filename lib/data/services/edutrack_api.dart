import 'dart:convert';

import '../../core/services/api_client.dart';
import '../models/app_user.dart';
import '../models/department.dart';
import '../models/explore.dart';
import '../models/teacher.dart';
import '../models/user_role.dart';

class ServerStatus {
  const ServerStatus({required this.departments, this.needsSetup = false});

  final List<Department> departments;

  /// True on a brand-new server: nobody has an admin account yet.
  final bool needsSetup;

  /// Departments that still need their first admin.
  List<Department> get needingSetup =>
      departments.where((d) => !d.hasAdmin).toList();
}

/// A file turned into upload CSV by the server.
class ConvertedFile {
  const ConvertedFile({
    required this.csv,
    required this.rows,
    required this.source,
  });

  final String csv;
  final int rows;

  /// What kind of file it was: CSV, Excel, Word, PDF, text, JSON.
  final String source;
}

class UploadResult {
  const UploadResult({required this.added, this.updated = 0});

  final int added;
  final int updated;
}

/// The server calls that are not plain CRUD: login, accounts,
/// teacher + login together, file uploads.
class EduTrackApi {
  const EduTrackApi(this.client);

  final ApiClient client;

  // ---------- Auth (public) ----------

  Future<ServerStatus> status() async {
    final m = await client.get('/auth/status') as Map<String, dynamic>;
    return ServerStatus(
      needsSetup: m['needsSetup'] as bool? ?? false,
      departments: [
        for (final d in m['departments'] as List<dynamic>)
          Department.fromMap(d as Map<String, dynamic>),
      ],
    );
  }

  /// Anyone can create their own (student, read-only) account; the
  /// department is optional. The app then signs in.
  Future<AppUser> registerStudent({
    required String name,
    required String email,
    required String password,
    int? departmentId,
  }) async => _userOf(
    await client.post('/auth/register', {
      'name': name.trim(),
      'email': email.trim(),
      'password': password,
      'departmentId': ?departmentId,
    }),
  );

  /// First-time setup: the university's main admin (the app then signs in).
  Future<AppUser> setupAdmin({
    required String name,
    required String email,
    required String password,
    required int departmentId,
  }) async => _userOf(
    await client.post('/auth/setup', {
      'name': name.trim(),
      'email': email.trim(),
      'password': password,
      'departmentId': departmentId,
    }),
  );

  /// Right after signing in: checks the role (when one was chosen) and
  /// department, and returns the EduTrack account with its real role.
  Future<AppUser> session({UserRole? role, int? departmentId}) async => _userOf(
    await client.post('/auth/session', {
      'role': ?role?.name,
      'departmentId': ?departmentId,
    }),
  );

  /// After "Continue with Google": makes the account if this Google login
  /// has none yet — a student, or (first-time setup only) the main admin.
  Future<AppUser> googleAccount({
    required UserRole role,
    int? departmentId,
  }) async => _userOf(
    await client.post('/auth/google', {
      'role': role.name,
      'departmentId': ?departmentId,
    }),
  );

  /// Moves an account made before the switch to Firebase (same password).
  Future<void> migrate(String email, String password) => client.post(
    '/auth/migrate',
    {'email': email.trim(), 'password': password},
  );

  Future<AppUser> me() async =>
      AppUser.fromMap(await client.get('/auth/me') as Map<String, dynamic>);

  static AppUser _userOf(dynamic body) => AppUser.fromMap(
    (body as Map<String, dynamic>)['user'] as Map<String, dynamic>,
  );

  // ---------- Every department (read-only, anyone logged in) ----------

  /// Departments (name / code / faculty) and courses (code / title) of
  /// the whole university. An empty [query] lists every department.
  Future<ExploreResult> exploreSearch(String query) async =>
      ExploreResult.fromMap(
        await client.get(
          '/explore/search?q=${Uri.encodeQueryComponent(query.trim())}',
        ) as Map<String, dynamic>,
      );

  /// Everything of one department: courses, teachers, routine, exams.
  Future<DepartmentDetail> exploreDepartment(int id) async =>
      DepartmentDetail.fromMap(
        await client.get('/explore/departments/$id') as Map<String, dynamic>,
      );

  // ---------- Admin ----------

  Future<void> createAdmin({
    required String name,
    required String email,
    required String password,
  }) => client.post('/users', {
    'name': name.trim(),
    'email': email.trim(),
    'password': password,
  });

  Future<void> setAccess(String userId, bool isActive) => client.patch(
    '/users/${Uri.encodeComponent(userId)}',
    {'isActive': isActive},
  );

  Future<void> setPassword(String userId, String password) => client.patch(
    '/users/${Uri.encodeComponent(userId)}',
    {'password': password},
  );

  /// Creates or updates a teacher and their login. For an existing
  /// teacher an empty [password] keeps the old one.
  Future<Teacher> saveTeacher({
    String? id,
    required String name,
    required String email,
    required String designation,
    required String phone,
    required String password,
    required bool hasAccess,
  }) async {
    final body = {
      'name': name.trim(),
      'email': email.trim(),
      'designation': designation.trim(),
      'phone': phone.trim(),
      'password': password,
      'hasAccess': hasAccess,
    };
    final res = id == null
        ? await client.post('/teachers', body)
        : await client.put('/teachers/${Uri.encodeComponent(id)}', body);
    return Teacher.fromMap(res as Map<String, dynamic>);
  }

  /// CSV columns: course, teacher (email or name), day, start, end, room.
  /// [replace] = delete the old routine first.
  Future<UploadResult> uploadRoutine(
    String csv, {
    required bool replace,
  }) async {
    final m = await client.post('/schedules/upload', {
      'csv': csv,
      'mode': replace ? 'replace' : 'append',
    }) as Map<String, dynamic>;
    return UploadResult(added: (m['added'] as num).toInt());
  }

  /// CSV columns: code, title, credit, semester, marks, description.
  Future<UploadResult> uploadSyllabus(String csv) async {
    final m = await client.post('/courses/upload', {
      'csv': csv,
    }) as Map<String, dynamic>;
    return UploadResult(
      added: (m['added'] as num).toInt(),
      updated: (m['updated'] as num).toInt(),
    );
  }

  /// Exam routine. CSV columns: course, type, date, start, end, room, note.
  /// Rows without a type use [defaultType] (`mid` / `final`).
  /// [replace] = first delete the old exams of the types in the file.
  Future<UploadResult> uploadExams(
    String csv, {
    String? defaultType,
    required bool replace,
  }) async {
    final m = await client.post('/exams/upload', {
      'csv': csv,
      'defaultType': ?defaultType,
      'mode': replace ? 'replace' : 'append',
    }) as Map<String, dynamic>;
    return UploadResult(
      added: (m['added'] as num).toInt(),
      updated: (m['updated'] as num).toInt(),
    );
  }

  /// Main admin: departments list (CSV columns code,name,faculty).
  Future<UploadResult> uploadDepartments(String csv) async {
    final m = await client.post('/departments/upload', {
      'csv': csv,
    }) as Map<String, dynamic>;
    return UploadResult(
      added: (m['added'] as num).toInt(),
      updated: (m['updated'] as num).toInt(),
    );
  }

  /// Any file (CSV, Excel, Word, PDF, text, JSON) → upload CSV.
  /// [kind] is `routine`, `syllabus` or `departments`.
  Future<ConvertedFile> convertFile({
    required String kind,
    required String fileName,
    required List<int> bytes,
  }) async {
    final m = await client.post('/import/convert', {
      'kind': kind,
      'fileName': fileName,
      'data': base64Encode(bytes),
    }, const Duration(seconds: 90)) as Map<String, dynamic>;
    return ConvertedFile(
      csv: m['csv'] as String,
      rows: (m['rows'] as num).toInt(),
      source: m['source'] as String? ?? '',
    );
  }

  // ---------- Main admin: departments ----------

  Future<List<Department>> departments() async => [
    for (final d in await client.get('/departments') as List<dynamic>)
      Department.fromMap(d as Map<String, dynamic>),
  ];

  Future<Department> saveDepartment({
    int? id,
    required String code,
    required String name,
    required String faculty,
  }) async {
    final body = {
      'code': code.trim(),
      'name': name.trim(),
      'faculty': faculty.trim(),
    };
    final res = id == null
        ? await client.post('/departments', body)
        : await client.put('/departments/$id', body);
    return Department.fromMap(res as Map<String, dynamic>);
  }

  Future<void> deleteDepartment(int id) => client.delete('/departments/$id');

  Future<List<AppUser>> departmentAdmins(int id) async => [
    for (final u
        in await client.get('/departments/$id/admins') as List<dynamic>)
      AppUser.fromMap(u as Map<String, dynamic>),
  ];

  /// Makes [email] the department's admin. An email that already has an
  /// account (e.g. registered on the login page) only needs the email; a
  /// new email also needs [name] and [password] for its new login.
  Future<void> addDepartmentAdmin(
    int id, {
    required String email,
    String? name,
    String? password,
  }) => client.post('/departments/$id/admins', {
    'email': email.trim(),
    'name': ?name?.trim(),
    'password': ?password,
  });

  // ---------- Main admin: accounts ----------

  /// [status]: 'pending' (waiting for approval), 'approved', or all.
  Future<List<AppUser>> accounts({String? status}) async => [
    for (final u in await client.get(
      status == null ? '/accounts' : '/accounts?status=$status',
    ) as List<dynamic>)
      AppUser.fromMap(u as Map<String, dynamic>),
  ];

  Future<void> approveAccount(String id) =>
      client.post('/accounts/$id/approve');

  /// Removes a waiting account (and its login).
  Future<void> rejectAccount(String id) => client.delete('/accounts/$id');

  /// The account stays, as a read-only student of the department.
  Future<void> removeDepartmentAdmin(int id, String userId) =>
      client.delete('/departments/$id/admins/$userId');

  Future<void> deleteWholeRoutine() => client.delete('/schedules');

  /// Deletes teachers, routine and exams (the syllabus stays).
  Future<void> eraseDepartmentData() => client.post('/admin/erase');
}
