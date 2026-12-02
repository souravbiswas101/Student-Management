import 'package:material_ui/material_ui.dart';

import '../data/models/course_offering.dart';
import '../data/services/syllabus_service.dart';
import 'course_provider.dart';
import 'exam_provider.dart';
import 'schedule_provider.dart';
import 'teacher_provider.dart';

/// The global search:
/// - type a teacher's name → that teacher's whole weekly routine
/// - type a course code or title → the course, its classes, and whether a
///   mid-term / final exam is scheduled.
///
/// It listens to the other providers, so any change made by the Admin
/// shows up here as soon as the data is reloaded.
class SyllabusProvider extends ChangeNotifier {
  SyllabusProvider({
    required this.courses,
    required this.schedules,
    required this.teachers,
    required this.exams,
    this.service = const SyllabusService(),
  }) {
    for (final p in _sources) {
      p.addListener(notifyListeners);
    }
  }

  final CourseProvider courses;
  final ScheduleProvider schedules;
  final TeacherProvider teachers;
  final ExamProvider exams;
  final SyllabusService service;

  List<ChangeNotifier> get _sources => [courses, schedules, teachers, exams];

  String _query = '';

  /// Semester shown on the admin Courses tab (1–8).
  int _semester = 1;
  int get semester => _semester;

  void setSemester(int value) {
    if (value == _semester) return;
    _semester = value;
    notifyListeners();
  }

  String get query => _query;

  bool get isLoading =>
      courses.isLoading || schedules.isLoading || teachers.isLoading;

  void setQuery(String value) {
    if (value == _query) return;
    _query = value;
    notifyListeners();
  }

  /// Courses matching the query (all courses when the query is empty).
  List<CourseOffering> get results => service.search(
    query: _query,
    courses: courses.items,
    schedules: schedules.items,
    teachers: teachers.items,
    exams: exams.items,
  );

  /// Teachers whose name matches the query, with their full routine.
  List<TeacherRoutine> get teacherResults => service.searchTeachers(
    query: _query,
    teachers: teachers.items,
    schedules: schedules.items,
    courses: courses.items,
  );

  @override
  void dispose() {
    for (final p in _sources) {
      p.removeListener(notifyListeners);
    }
    super.dispose();
  }
}
