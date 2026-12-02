import 'package:flutter/widgets.dart';

import 'app_tokens.dart';

/// Type scale: 12 / 14 / 16 / 20 / 26.
///
/// "Source Serif 4" is used only for screen titles ([display], [title]).
/// Everything else is "Inter".
class AppType {
  AppType._();

  static const String sans = 'Inter';
  static const String serif = 'SourceSerif4';

  /// Large screen title (e.g. top of a dashboard or a detail page).
  static const TextStyle display = TextStyle(
    fontFamily: serif,
    fontSize: 26,
    height: 32 / 26,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.2,
    color: AppPalette.text,
  );

  /// App bar / screen title.
  static const TextStyle title = TextStyle(
    fontFamily: serif,
    fontSize: 20,
    height: 26 / 20,
    fontWeight: FontWeight.w600,
    color: AppPalette.text,
  );

  /// Card and list headings.
  static const TextStyle heading = TextStyle(
    fontFamily: sans,
    fontSize: 16,
    height: 24 / 16,
    fontWeight: FontWeight.w600,
    color: AppPalette.text,
  );

  static const TextStyle body = TextStyle(
    fontFamily: sans,
    fontSize: 16,
    height: 24 / 16,
    fontWeight: FontWeight.w400,
    color: AppPalette.text,
  );

  static const TextStyle bodySmall = TextStyle(
    fontFamily: sans,
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w400,
    color: AppPalette.textMuted,
  );

  /// Buttons, field labels, tile titles.
  static const TextStyle label = TextStyle(
    fontFamily: sans,
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w500,
    color: AppPalette.text,
  );

  static const TextStyle caption = TextStyle(
    fontFamily: sans,
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w400,
    color: AppPalette.textMuted,
  );

  /// Small uppercase group label (section headers).
  static const TextStyle overline = TextStyle(
    fontFamily: sans,
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.6,
    color: AppPalette.textMuted,
  );

  /// Figures that line up in columns (marks, times, counts).
  static const List<FontFeature> tabular = [FontFeature.tabularFigures()];
}
