import 'package:flutter/widgets.dart';

/// Raw colour palette. Screens should prefer [Theme] / these named roles
/// over hex values, so the whole app can be re-tuned from this one file.
///
/// Rules:
/// - One accent ([accent], bottle green) for primary actions and selection.
/// - One secondary ([secondary], muted amber) used sparingly for emphasis.
/// - Status colours ([success], [warning], [danger], [info]) are only for
///   status: badges, validation, alerts. Never for decoration.
class AppPalette {
  AppPalette._();

  // Surfaces
  static const Color background = Color(0xFFFAFAF7);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceSunken = Color(0xFFF2F1EC);

  // Text
  static const Color text = Color(0xFF1C1C1A);
  static const Color textMuted = Color(0xFF5F5E5A);
  static const Color textSubtle = Color(0xFF8A8984);
  static const Color textOnAccent = Color(0xFFFFFFFF);

  // Lines
  static const Color border = Color(0xFFE4E3DD);
  static const Color borderStrong = Color(0xFFCFCDC6);

  // Accent: bottle green
  static const Color accent = Color(0xFF1F4D3A);
  static const Color accentPressed = Color(0xFF173A2C);
  static const Color accentTint = Color(0xFFE7EEEA);

  // Secondary: muted amber
  static const Color secondary = Color(0xFFB7791F);
  static const Color secondaryTint = Color(0xFFF6EEDF);

  // Status (foreground / tinted background pairs)
  static const Color success = Color(0xFF2D6A44);
  static const Color successTint = Color(0xFFE8F1EA);
  static const Color warning = Color(0xFF9A5B0B);
  static const Color warningTint = Color(0xFFFAEFDD);
  static const Color danger = Color(0xFFB3261E);
  static const Color dangerTint = Color(0xFFFAE9E7);
  static const Color info = Color(0xFF235A8C);
  static const Color infoTint = Color(0xFFE7EEF5);

  static const Color scrim = Color(0x661C1C1A);
}

/// 4/8 spacing grid. Use these instead of ad-hoc numbers.
class AppSpace {
  AppSpace._();

  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 48;

  /// Horizontal padding for screen content.
  static const double screen = 16;
}

class AppRadius {
  AppRadius._();

  /// Default radius for cards, fields, buttons, sheets, dialogs.
  static const double md = 8;

  /// Small elements only: badges, skeleton lines.
  static const double sm = 4;

  static const BorderRadius card = BorderRadius.all(Radius.circular(md));
  static const BorderRadius small = BorderRadius.all(Radius.circular(sm));
}

class AppSizes {
  AppSizes._();

  static const double touchTarget = 48;
  static const double icon = 22;
  static const double iconSmall = 18;
  static const double hairline = 1;
  static const double avatar = 40;
}
