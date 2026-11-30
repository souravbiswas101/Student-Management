import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';

/// The three kinds of users in the app.
enum UserRole {
  admin(
    label: 'Admin',
    description: 'Manage everything & grant access',
    icon: Icons.admin_panel_settings_rounded,
    color: AppColors.admin,
  ),
  teacher(
    label: 'Teacher',
    description: 'See your classes & syllabus',
    icon: Icons.co_present_rounded,
    color: AppColors.teacher,
  ),
  student(
    label: 'Student',
    description: 'Routine, exams & who teaches when',
    icon: Icons.school_rounded,
    color: AppColors.student,
  );

  const UserRole({
    required this.label,
    required this.description,
    required this.icon,
    required this.color,
  });

  final String label;
  final String description;
  final IconData icon;
  final Color color;
}
