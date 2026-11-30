import '../data/models/app_user.dart';
import '../data/models/user_role.dart';
import 'crud_provider.dart';

/// Login accounts of the department (Admin only).
/// Changes go through [AdminActions], which then reloads this list.
class UserProvider extends CrudProvider<AppUser> {
  UserProvider(super.repository);

  List<AppUser> byRole(UserRole role) =>
      items.where((u) => u.role == role).toList();

  int get activeCount => items.where((u) => u.isActive).length;

  AppUser? byId(String id) {
    for (final u in items) {
      if (u.id == id) return u;
    }
    return null;
  }

  AppUser? byTeacherId(String teacherId) {
    for (final u in items) {
      if (u.teacherId == teacherId) return u;
    }
    return null;
  }
}
