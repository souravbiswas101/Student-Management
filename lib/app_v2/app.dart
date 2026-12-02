import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/theme.dart';
import 'config.dart';
import 'features/auth/auth_controller.dart';
import 'router.dart';

class StudentManagementApp extends ConsumerStatefulWidget {
  const StudentManagementApp({super.key});

  @override
  ConsumerState<StudentManagementApp> createState() =>
      _StudentManagementAppState();
}

class _StudentManagementAppState extends ConsumerState<StudentManagementApp> {
  // Coming back to the app re-checks the profile, so an account that was
  // deactivated meanwhile is signed out.
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () => ref.read(authControllerProvider.notifier).refresh(),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: AppConfig.universityName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      routerConfig: ref.watch(routerProvider),
    );
  }
}
