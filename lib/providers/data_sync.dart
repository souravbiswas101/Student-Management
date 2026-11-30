import 'package:material_ui/material_ui.dart';

import '../data/models/user_role.dart';
import '../data/repositories/app_repositories.dart';
import 'auth_provider.dart';
import 'course_provider.dart';
import 'crud_provider.dart';
import 'exam_provider.dart';
import 'schedule_provider.dart';
import 'teacher_provider.dart';
import 'user_provider.dart';

/// Loads the department's data from the server when someone logs in,
/// and clears it (plus the offline copy) when they log out.
/// Screens call [reloadAll] for pull-to-refresh.
class DataSync extends ChangeNotifier {
  DataSync({
    required this.auth,
    required this.repositories,
    required this.users,
    required this.teachers,
    required this.courses,
    required this.schedules,
    required this.exams,
  }) {
    auth.addListener(_onAuthChanged);
    _onAuthChanged();
  }

  final AuthProvider auth;
  final AppRepositories repositories;
  final UserProvider users;
  final TeacherProvider teachers;
  final CourseProvider courses;
  final ScheduleProvider schedules;
  final ExamProvider exams;

  String? _loadedFor;
  bool _busy = false;

  bool get isBusy => _busy;

  /// First error from the last reload (e.g. offline), or null.
  String? get error => <CrudProvider<Object?>>[
    teachers,
    courses,
    schedules,
    exams,
  ].map((p) => p.error).nonNulls.firstOrNull;

  Future<void> reloadAll() async {
    final user = auth.currentUser;
    if (user == null) return;
    _busy = true;
    notifyListeners();
    try {
      await Future.wait([
        teachers.load(),
        courses.load(),
        schedules.load(),
        exams.load(),
        if (user.role == UserRole.admin) users.load(),
      ]);
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  void _onAuthChanged() {
    // Reload when someone logs in/out, or the main admin opens another
    // department.
    final key = auth.dataKey;
    if (key == _loadedFor) return;
    final switched = _loadedFor != null && key != null;
    _loadedFor = key;
    if (switched) {
      for (final p in <CrudProvider<Object?>>[
        users,
        teachers,
        courses,
        schedules,
        exams,
      ]) {
        p.clear();
      }
      repositories.clearCaches();
      reloadAll();
    } else if (key == null) {
      for (final p in <CrudProvider<Object?>>[
        users,
        teachers,
        courses,
        schedules,
        exams,
      ]) {
        p.clear();
      }
      repositories.clearCaches();
    } else {
      reloadAll();
    }
  }

  @override
  void dispose() {
    auth.removeListener(_onAuthChanged);
    super.dispose();
  }
}
