import 'package:material_ui/material_ui.dart';

import 'app_tokens.dart';

/// Older colour names still used by existing screens, now mapped onto the
/// design system palette. New code should use [AppPalette] directly.
class AppColors {
  AppColors._();

  static const Color primary = AppPalette.accent;
  static const Color primaryDark = AppPalette.accentPressed;
  static const Color secondary = AppPalette.secondary;
  static const Color accent = AppPalette.secondary;

  static const Color background = AppPalette.background;
  static const Color surface = AppPalette.surface;
  static const Color textPrimary = AppPalette.text;
  static const Color textSecondary = AppPalette.textMuted;

  // Role colours: kept calm on purpose (roles are not status).
  static const Color admin = AppPalette.accent;
  static const Color teacher = AppPalette.secondary;
  static const Color student = AppPalette.textMuted;
}
