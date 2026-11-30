import '../core/errors/app_exception.dart';
import '../data/models/exam.dart';
import '../data/services/syllabus_service.dart';
import 'crud_provider.dart';

/// Mid-term and final exams. Admin adds them; everyone can see them.
class ExamProvider extends CrudProvider<Exam> {
  ExamProvider(super.repository);

  List<Exam> _sorted(Iterable<Exam> list) =>
      list.toList()..sort((a, b) => a.startsAt.compareTo(b.startsAt));

  /// All exams, soonest first.
  List<Exam> get sorted => _sorted(items);

  List<Exam> get upcoming => _sorted(items.where((e) => e.isUpcoming()));

  List<Exam> forCourse(String code) =>
      _sorted(items.where((e) => SyllabusService.sameCode(e.courseCode, code)));

  Future<void> add(Exam exam) {
    _validate(exam);
    return addItem(exam);
  }

  Future<void> update(Exam exam) {
    _validate(exam);
    return updateItem(exam);
  }

  void _validate(Exam e) {
    if (e.courseCode.trim().isEmpty) {
      throw const ValidationException('Choose a course.');
    }
    if (e.endMinutes <= e.startMinutes) {
      throw const ValidationException('End time must be after start time.');
    }
  }
}
