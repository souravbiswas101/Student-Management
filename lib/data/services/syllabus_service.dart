import '../models/class_schedule.dart';
import '../models/course.dart';
import '../models/course_offering.dart';
import '../models/exam.dart';
import '../models/teacher.dart';

/// Pure logic (no Flutter) that joins courses, schedules, exams and
/// teachers for the global search. Easy to unit-test.
class SyllabusService {
  const SyllabusService();

  /// Courses matching [query] (by code or title), each with its classes
  /// sorted by day/time and its exams sorted by date.
  /// Courses are sorted by semester, then code.
  List<CourseOffering> search({
    required String query,
    required List<Course> courses,
    required List<ClassSchedule> schedules,
    required List<Teacher> teachers,
    List<Exam> exams = const [],
  }) {
    final teacherById = {for (final t in teachers) t.id: t};

    final matched = courses.where((c) => c.matches(query)).toList()
      ..sort((a, b) {
        final bySemester = a.semester.compareTo(b.semester);
        return bySemester != 0 ? bySemester : a.code.compareTo(b.code);
      });

    return [
      for (final course in matched)
        CourseOffering(
          course: course,
          classes:
              (schedules
                      .where((s) => sameCode(s.courseCode, course.code))
                      .toList()
                    ..sort(compareSchedules))
                  .map(
                    (s) => ScheduledClass(
                      schedule: s,
                      teacher: teacherById[s.teacherId],
                    ),
                  )
                  .toList(),
          exams:
              exams.where((e) => sameCode(e.courseCode, course.code)).toList()
                ..sort((a, b) => a.startsAt.compareTo(b.startsAt)),
        ),
    ];
  }

  /// Teachers whose name contains [query], each with their full weekly
  /// routine. An empty query returns nothing.
  List<TeacherRoutine> searchTeachers({
    required String query,
    required List<Teacher> teachers,
    required List<ClassSchedule> schedules,
    required List<Course> courses,
  }) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final courseByCode = {for (final c in courses) Course.compact(c.code): c};
    final matched =
        teachers.where((t) => t.name.toLowerCase().contains(q)).toList()
          ..sort((a, b) => a.name.compareTo(b.name));
    return [
      for (final t in matched)
        TeacherRoutine(
          teacher: t,
          classes:
              (schedules.where((s) => s.teacherId == t.id).toList()
                    ..sort(compareSchedules))
                  .map(
                    (s) => ScheduledClass(
                      schedule: s,
                      teacher: t,
                      course: courseByCode[Course.compact(s.courseCode)],
                    ),
                  )
                  .toList(),
        ),
    ];
  }

  static bool sameCode(String a, String b) =>
      Course.compact(a) == Course.compact(b);

  /// Orders by week day (Sat → Fri), then start time.
  static int compareSchedules(ClassSchedule a, ClassSchedule b) {
    final byDay = a.day.index.compareTo(b.day.index);
    return byDay != 0 ? byDay : a.startMinutes.compareTo(b.startMinutes);
  }
}
