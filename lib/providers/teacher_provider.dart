import '../core/errors/app_exception.dart';
import '../data/models/teacher.dart';
import 'crud_provider.dart';

class TeacherProvider extends CrudProvider<Teacher> {
  TeacherProvider(super.repository);

  Teacher? byId(String id) {
    for (final t in items) {
      if (t.id == id) return t;
    }
    return null;
  }

  List<String> get departments =>
      (items.map((t) => t.department).toSet().toList()..sort());

  List<Teacher> search(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return items;
    return items
        .where(
          (t) =>
              t.name.toLowerCase().contains(q) ||
              t.department.toLowerCase().contains(q) ||
              t.email.toLowerCase().contains(q),
        )
        .toList();
  }

  Future<void> add(Teacher teacher) {
    _validate(teacher);
    return addItem(teacher);
  }

  Future<void> update(Teacher teacher) {
    _validate(teacher);
    return updateItem(teacher);
  }

  void _validate(Teacher t) {
    if (t.name.trim().isEmpty) {
      throw const ValidationException('Teacher name is required.');
    }
    if (!t.email.contains('@')) {
      throw const ValidationException('Enter a valid email.');
    }
  }
}
