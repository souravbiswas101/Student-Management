import 'package:material_ui/material_ui.dart';

/// Brand colour palette for EduTrack.
class AppColors {
  AppColors._();

  static const Color primary = Color(0xFF4F46E5); // Indigo
  static const Color primaryDark = Color(0xFF3730A3);
  static const Color secondary = Color(0xFF14B8A6); // Teal
  static const Color accent = Color(0xFFF59E0B); // Amber

  static const Color background = Color(0xFFF6F7FB);
  static const Color surface = Colors.white;
  static const Color textPrimary = Color(0xFF1F2937);
  static const Color textSecondary = Color(0xFF6B7280);

  // Role colours
  static const Color admin = Color(0xFF4F46E5);
  static const Color teacher = Color(0xFF0EA5E9);
  static const Color student = Color(0xFF14B8A6);

  static const LinearGradient brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [primary, Color(0xFF6366F1), secondary],
  );
}
