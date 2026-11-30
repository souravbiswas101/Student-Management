import '../core/errors/app_exception.dart';
import '../data/models/class_schedule.dart';
import '../data/services/syllabus_service.dart';
import 'crud_provider.dart';

/// Class routine. Blocks clashes: the same room or the same teacher
/// can't have two classes at overlapping times.
class ScheduleProvider extends CrudProvider<ClassSchedule> {
  ScheduleProvider(super.repository);

  List<ClassSchedule> _sorted(Iterable<ClassSchedule> list) =>
      list.toList()..sort(SyllabusService.compareSchedules);

  List<ClassSchedule> forCourse(String code) =>
      _sorted(items.where((s) => SyllabusService.sameCode(s.courseCode, code)));

  List<ClassSchedule> forTeacher(String teacherId) =>
      _sorted(items.where((s) => s.teacherId == teacherId));

  List<ClassSchedule> forDay(WeekDay day) =>
      _sorted(items.where((s) => s.day == day));

  List<ClassSchedule> get today =>
      forDay(WeekDayX.fromDateTime(DateTime.now()));

  /// Returns a human-readable reason if [s] clashes with an existing
  /// class, otherwise null.
  String? findConflict(ClassSchedule s) {
    for (final other in items) {
      if (other.id == s.id || !s.overlaps(other)) continue;
      if (other.room.trim().toLowerCase() == s.room.trim().toLowerCase()) {
        return '${other.room} is already booked for ${other.courseCode} '
            'on ${other.day.label}, ${other.timeRange}.';
      }
      if (other.teacherId == s.teacherId) {
        return 'This teacher already has ${other.courseCode} '
            'on ${other.day.label}, ${other.timeRange}.';
      }
    }
    return null;
  }

  Future<void> add(ClassSchedule s) {
    _validate(s);
    return addItem(s);
  }

  Future<void> update(ClassSchedule s) {
    _validate(s);
    return updateItem(s);
  }

  void _validate(ClassSchedule s) {
    if (s.room.trim().isEmpty) {
      throw const ValidationException('Room is required.');
    }
    if (s.endMinutes <= s.startMinutes) {
      throw const ValidationException('End time must be after start time.');
    }
    final conflict = findConflict(s);
    if (conflict != null) throw ScheduleConflictException(conflict);
  }
}
