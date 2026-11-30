import '../../core/services/api_client.dart';
import '../../core/services/key_value_store.dart';
import '../models/app_user.dart';
import '../models/class_schedule.dart';
import '../models/course.dart';
import '../models/exam.dart';
import '../models/teacher.dart';
import 'api_repository.dart';
import 'crud_repository.dart';

/// One place that holds every repository the app uses.
/// The app uses the server ([AppRepositories.api]); tests use memory.
class AppRepositories {
  const AppRepositories({
    required this.users,
    required this.teachers,
    required this.courses,
    required this.schedules,
    required this.exams,
  });

  final CrudRepository<AppUser> users;
  final CrudRepository<Teacher> teachers;
  final CrudRepository<Course> courses;
  final CrudRepository<ClassSchedule> schedules;
  final CrudRepository<Exam> exams;

  List<CrudRepository<Object?>> get all => [
    users,
    teachers,
    courses,
    schedules,
    exams,
  ];

  /// Shared data on the EduTrack server (scoped to the user's department
  /// by the JWT). Lists are cached in [cache] for offline use.
  factory AppRepositories.api(ApiClient client, {KeyValueStore? cache}) {
    return AppRepositories(
      users: ApiRepository<AppUser>(
        client: client,
        path: '/users',
        idOf: (u) => u.id,
        toMap: (u) => u.toMap(),
        fromMap: AppUser.fromMap,
      ),
      teachers: ApiRepository<Teacher>(
        client: client,
        path: '/teachers',
        idOf: (t) => t.id,
        toMap: (t) => t.toMap(),
        fromMap: Teacher.fromMap,
        cache: cache,
      ),
      courses: ApiRepository<Course>(
        client: client,
        path: '/courses',
        idOf: (c) => c.code,
        toMap: (c) => c.toMap(),
        fromMap: Course.fromMap,
        cache: cache,
      ),
      schedules: ApiRepository<ClassSchedule>(
        client: client,
        path: '/schedules',
        idOf: (s) => s.id,
        toMap: (s) => s.toMap(),
        fromMap: ClassSchedule.fromMap,
        cache: cache,
      ),
      exams: ApiRepository<Exam>(
        client: client,
        path: '/exams',
        idOf: (e) => e.id,
        toMap: (e) => e.toMap(),
        fromMap: Exam.fromMap,
        cache: cache,
      ),
    );
  }

  /// Memory only (for tests).
  factory AppRepositories.inMemory() {
    return AppRepositories(
      users: InMemoryRepository<AppUser>(idOf: (u) => u.id, entityName: 'User'),
      teachers: InMemoryRepository<Teacher>(
        idOf: (t) => t.id,
        entityName: 'Teacher',
      ),
      courses: InMemoryRepository<Course>(
        idOf: (c) => c.code,
        entityName: 'Course',
      ),
      schedules: InMemoryRepository<ClassSchedule>(
        idOf: (s) => s.id,
        entityName: 'Class schedule',
      ),
      exams: InMemoryRepository<Exam>(idOf: (e) => e.id, entityName: 'Exam'),
    );
  }

  /// Removes offline copies (called on logout).
  Future<void> clearCaches() async {
    for (final r in all) {
      if (r is ApiRepository) await r.clearCache();
    }
  }
}
