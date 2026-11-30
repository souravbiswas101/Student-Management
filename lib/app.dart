import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'core/constants/app_constants.dart';
import 'core/routes/app_routes.dart';
import 'core/services/debug_log.dart';
import 'core/services/key_value_store.dart';
import 'core/services/notification_service.dart';
import 'core/theme/app_theme.dart';
import 'data/repositories/app_repositories.dart';
import 'data/services/edutrack_api.dart';
import 'features/debug/debug_button.dart';
import 'providers/admin_actions.dart';
import 'providers/auth_provider.dart';
import 'providers/course_provider.dart';
import 'providers/data_sync.dart';
import 'providers/exam_provider.dart';
import 'providers/reminder_provider.dart';
import 'providers/schedule_provider.dart';
import 'core/services/login_service.dart';
import 'providers/syllabus_provider.dart';
import 'providers/teacher_provider.dart';
import 'providers/user_provider.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

class EduTrackApp extends StatelessWidget {
  const EduTrackApp({
    super.key,
    required this.store,
    required this.api,
    required this.repositories,
    required this.notifications,
    required this.login,
  });

  final KeyValueStore store;
  final EduTrackApi api;
  final AppRepositories repositories;
  final NotificationService notifications;
  final LoginService login;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider.value(value: api),
        Provider<KeyValueStore>.value(value: store),
        ChangeNotifierProvider.value(value: DebugLog.instance),
        // Lists start empty; DataSync loads them after login.
        ChangeNotifierProvider(create: (_) => UserProvider(repositories.users)),
        ChangeNotifierProvider(
          create: (_) => TeacherProvider(repositories.teachers),
        ),
        ChangeNotifierProvider(
          create: (_) => CourseProvider(repositories.courses),
        ),
        ChangeNotifierProvider(
          create: (_) => ScheduleProvider(repositories.schedules),
        ),
        ChangeNotifierProvider(create: (_) => ExamProvider(repositories.exams)),
        ChangeNotifierProvider(
          create: (_) => AuthProvider(store: store, api: api, login: login),
        ),
        ChangeNotifierProvider(
          lazy: false,
          create: (context) => DataSync(
            auth: context.read<AuthProvider>(),
            repositories: repositories,
            users: context.read<UserProvider>(),
            teachers: context.read<TeacherProvider>(),
            courses: context.read<CourseProvider>(),
            schedules: context.read<ScheduleProvider>(),
            exams: context.read<ExamProvider>(),
            watchAppLifecycle: true,
          ),
        ),
        ChangeNotifierProvider(
          create: (context) => SyllabusProvider(
            courses: context.read<CourseProvider>(),
            schedules: context.read<ScheduleProvider>(),
            teachers: context.read<TeacherProvider>(),
            exams: context.read<ExamProvider>(),
          ),
        ),
        ChangeNotifierProvider(
          lazy: false, // keep alarms in sync from app start
          create: (context) => ReminderProvider(
            store: store,
            notifications: notifications,
            schedules: context.read<ScheduleProvider>(),
            courses: context.read<CourseProvider>(),
            teachers: context.read<TeacherProvider>(),
          ),
        ),
        Provider(
          create: (context) => AdminActions(
            api: api,
            users: context.read<UserProvider>(),
            teachers: context.read<TeacherProvider>(),
            courses: context.read<CourseProvider>(),
            schedules: context.read<ScheduleProvider>(),
            exams: context.read<ExamProvider>(),
          ),
        ),
      ],
      child: MaterialApp(
        navigatorKey: navigatorKey,
        builder: (context, child) => DebugLog.showButton
            ? DebugButtonOverlay(navigatorKey: navigatorKey, child: child!)
            : child!,
        title: AppConstants.appName,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        initialRoute: AppRoutes.splash,
        onGenerateRoute: AppRoutes.onGenerateRoute,
      ),
    );
  }
}
