import '../core/errors/app_exception.dart';
import '../data/models/course.dart';
import 'crud_provider.dart';

class CourseProvider extends CrudProvider<Course> {
  CourseProvider(super.repository);

  /// Finds a course; "psy-102", "PSY102" and "PSY 102" are the same.
  Course? byCode(String code) {
    final key = Course.compact(code);
    for (final c in items) {
      if (Course.compact(c.code) == key) return c;
    }
    return null;
  }

  List<Course> search(String query) =>
      items.where((c) => c.matches(query)).toList();

  Future<void> add(Course course) {
    _validate(course);
    if (byCode(course.code) != null) {
      throw DuplicateException('Course code ${course.code} already exists.');
    }
    return addItem(course);
  }

  Future<void> update(Course course) {
    _validate(course);
    return updateItem(course);
  }

  void _validate(Course c) {
    if (c.code.trim().isEmpty) {
      throw const ValidationException('Course code is required.');
    }
    if (c.title.trim().isEmpty) {
      throw const ValidationException('Course title is required.');
    }
    if (c.credit <= 0) {
      throw const ValidationException('Credit must be greater than 0.');
    }
    if (c.semester < 1) {
      throw const ValidationException('Semester must be 1 or more.');
    }
  }
}
