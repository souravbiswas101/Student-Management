import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../routes.dart';
import '../../auth/auth_controller.dart';
import '../../lab_admin/lab_courses_screen.dart';
import 'course_overview_screen.dart';

/// "Edit" from a course page: the lab admin's course editor, for the
/// course's own department (also used by the central admin). Writes are
/// checked by RLS; this page only opens for people who can manage.
class CourseEditScreen extends ConsumerWidget {
  const CourseEditScreen({
    super.key,
    required this.courseId,
    required this.coursePath,
  });

  final String courseId;

  /// The course page this editor was opened from.
  final String coursePath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overview = ref.watch(courseOverviewProvider(courseId)).value;
    final role = ref.watch(currentProfileProvider)?.role;
    if (overview == null || role == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Padding(
          padding: const EdgeInsets.all(AppSpace.screen),
          child: SkeletonLoader.card(),
        ),
      );
    }
    return LabCourseScreen(
      courseId: courseId,
      departmentId: overview.department.id,
      exitTo: Routes.searchOf(role),
      pdfLocation: '$coursePath/pdf',
    );
  }
}
