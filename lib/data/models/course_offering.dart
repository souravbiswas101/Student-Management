import 'class_schedule.dart';
import 'course.dart';
import 'exam.dart';
import 'teacher.dart';

/// One class slot together with the teacher who takes it.
class ScheduledClass {
  const ScheduledClass({required this.schedule, this.teacher, this.course});

  final ClassSchedule schedule;

  /// Null if the teacher was removed.
  final Teacher? teacher;

  /// Filled in a teacher's routine (so the course title can be shown).
  final Course? course;

  String get teacherName => teacher?.name ?? 'Not assigned';
}

/// What a search for a course shows: the course itself, every class slot
/// (who teaches it, which day, what time, which room) and its exams.
class CourseOffering {
  const CourseOffering({
    required this.course,
    required this.classes,
    this.exams = const [],
  });

  final Course course;
  final List<ScheduledClass> classes;

  /// Sorted by date.
  final List<Exam> exams;

  /// Distinct teachers of this course.
  List<Teacher> get teachers {
    final seen = <String, Teacher>{};
    for (final c in classes) {
      final t = c.teacher;
      if (t != null) seen[t.id] = t;
    }
    return seen.values.toList();
  }

  List<Exam> examsOf(ExamType type) =>
      exams.where((e) => e.type == type).toList();
}

/// What a search for a teacher's name shows: their whole weekly routine.
class TeacherRoutine {
  const TeacherRoutine({required this.teacher, required this.classes});

  final Teacher teacher;

  /// Sorted by day, then start time.
  final List<ScheduledClass> classes;
}
