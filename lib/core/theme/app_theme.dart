import 'package:material_ui/material_ui.dart';

import 'app_tokens.dart';
import 'app_typography.dart';

/// The one Material theme for the whole app, built from the design tokens.
///
/// Look: warm off-white background, white surfaces with 1px hairline
/// borders instead of shadows, radius 8, one bottle-green accent.
class AppTheme {
  AppTheme._();

  static const BorderSide hairline = BorderSide(
    color: AppPalette.border,
    width: AppSizes.hairline,
  );

  static ThemeData get light {
    const scheme = ColorScheme(
      brightness: Brightness.light,
      primary: AppPalette.accent,
      onPrimary: AppPalette.textOnAccent,
      primaryContainer: AppPalette.accentTint,
      onPrimaryContainer: AppPalette.accent,
      secondary: AppPalette.secondary,
      onSecondary: Colors.white,
      secondaryContainer: AppPalette.secondaryTint,
      onSecondaryContainer: AppPalette.warning,
      tertiary: AppPalette.secondary,
      onTertiary: Colors.white,
      error: AppPalette.danger,
      onError: Colors.white,
      errorContainer: AppPalette.dangerTint,
      onErrorContainer: AppPalette.danger,
      surface: AppPalette.surface,
      onSurface: AppPalette.text,
      onSurfaceVariant: AppPalette.textMuted,
      surfaceContainerLowest: AppPalette.surface,
      surfaceContainerLow: AppPalette.background,
      surfaceContainer: AppPalette.background,
      surfaceContainerHigh: AppPalette.surfaceSunken,
      surfaceContainerHighest: AppPalette.surfaceSunken,
      outline: AppPalette.borderStrong,
      outlineVariant: AppPalette.border,
      shadow: Colors.black,
      scrim: AppPalette.scrim,
      inverseSurface: AppPalette.text,
      onInverseSurface: AppPalette.background,
      inversePrimary: AppPalette.accentTint,
      surfaceTint: Colors.transparent,
    );

    final cardShape = RoundedRectangleBorder(
      borderRadius: AppRadius.card,
      side: hairline,
    );
    const plainShape = RoundedRectangleBorder(borderRadius: AppRadius.card);

    final buttonText = AppType.label.copyWith(fontWeight: FontWeight.w600);
    const buttonSize = Size(64, AppSizes.touchTarget);
    const buttonPadding = EdgeInsets.symmetric(horizontal: AppSpace.md);

    OutlineInputBorder field(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: AppRadius.card,
          borderSide: BorderSide(color: color, width: width),
        );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: AppType.sans,
      scaffoldBackgroundColor: AppPalette.background,
      canvasColor: AppPalette.background,
      dividerColor: AppPalette.border,
      splashFactory: InkRipple.splashFactory,
      highlightColor: AppPalette.text.withValues(alpha: 0.04),
      splashColor: AppPalette.text.withValues(alpha: 0.06),
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
      textTheme: const TextTheme(
        displaySmall: AppType.display,
        headlineMedium: AppType.display,
        headlineSmall: AppType.display,
        titleLarge: AppType.title,
        titleMedium: AppType.heading,
        titleSmall: AppType.label,
        bodyLarge: AppType.body,
        bodyMedium: AppType.bodySmall,
        bodySmall: AppType.caption,
        labelLarge: AppType.label,
        labelMedium: AppType.caption,
        labelSmall: AppType.caption,
      ),
      iconTheme: const IconThemeData(
        size: AppSizes.icon,
        color: AppPalette.textMuted,
      ),
      primaryIconTheme: const IconThemeData(
        size: AppSizes.icon,
        color: AppPalette.textOnAccent,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppPalette.background,
        foregroundColor: AppPalette.text,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: AppSpace.md,
        titleTextStyle: AppType.title,
        iconTheme: IconThemeData(size: AppSizes.icon, color: AppPalette.text),
        actionsIconTheme: IconThemeData(
          size: AppSizes.icon,
          color: AppPalette.text,
        ),
        shape: Border(bottom: hairline),
      ),
      dividerTheme: const DividerThemeData(
        color: AppPalette.border,
        thickness: AppSizes.hairline,
        space: AppSizes.hairline,
      ),
      cardTheme: CardThemeData(
        color: AppPalette.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: cardShape,
      ),
      listTileTheme: const ListTileThemeData(
        minVerticalPadding: AppSpace.sm,
        minTileHeight: AppSizes.touchTarget + 8,
        contentPadding: EdgeInsets.symmetric(horizontal: AppSpace.md),
        iconColor: AppPalette.textMuted,
        titleTextStyle: AppType.label,
        subtitleTextStyle: AppType.caption,
        shape: plainShape,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppPalette.surface,
        isDense: false,
        constraints: const BoxConstraints(minHeight: AppSizes.touchTarget),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpace.sm,
          vertical: AppSpace.sm,
        ),
        hintStyle: AppType.body.copyWith(color: AppPalette.textSubtle),
        labelStyle: AppType.label.copyWith(color: AppPalette.textMuted),
        floatingLabelStyle: AppType.label.copyWith(color: AppPalette.accent),
        helperStyle: AppType.caption,
        errorStyle: AppType.caption.copyWith(color: AppPalette.danger),
        prefixIconColor: AppPalette.textMuted,
        suffixIconColor: AppPalette.textMuted,
        border: field(AppPalette.borderStrong),
        enabledBorder: field(AppPalette.borderStrong),
        disabledBorder: field(AppPalette.border),
        focusedBorder: field(AppPalette.accent, 1.5),
        errorBorder: field(AppPalette.danger),
        focusedErrorBorder: field(AppPalette.danger, 1.5),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppPalette.accent,
          foregroundColor: AppPalette.textOnAccent,
          disabledBackgroundColor: AppPalette.surfaceSunken,
          disabledForegroundColor: AppPalette.textSubtle,
          minimumSize: buttonSize,
          padding: buttonPadding,
          elevation: 0,
          shape: plainShape,
          textStyle: buttonText,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppPalette.accent,
          foregroundColor: AppPalette.textOnAccent,
          minimumSize: buttonSize,
          padding: buttonPadding,
          elevation: 0,
          shape: plainShape,
          textStyle: buttonText,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppPalette.text,
          backgroundColor: AppPalette.surface,
          minimumSize: buttonSize,
          padding: buttonPadding,
          side: const BorderSide(color: AppPalette.borderStrong),
          shape: plainShape,
          textStyle: buttonText,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppPalette.accent,
          minimumSize: const Size(48, AppSizes.touchTarget),
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
          shape: plainShape,
          textStyle: buttonText,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size.square(AppSizes.touchTarget),
          iconSize: AppSizes.icon,
          foregroundColor: AppPalette.text,
          shape: plainShape,
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppPalette.accent,
        foregroundColor: AppPalette.textOnAccent,
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        shape: plainShape,
        extendedTextStyle: TextStyle(
          fontFamily: AppType.sans,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppPalette.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 64,
        indicatorColor: AppPalette.accentTint,
        indicatorShape: plainShape,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => AppType.caption.copyWith(
            color: states.contains(WidgetState.selected)
                ? AppPalette.accent
                : AppPalette.textMuted,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w600
                : FontWeight.w500,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: AppSizes.icon,
            color: states.contains(WidgetState.selected)
                ? AppPalette.accent
                : AppPalette.textMuted,
          ),
        ),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: AppPalette.text,
        unselectedLabelColor: AppPalette.textMuted,
        labelStyle: buttonText,
        unselectedLabelStyle: AppType.label,
        indicatorColor: AppPalette.accent,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: AppPalette.border,
        dividerHeight: AppSizes.hairline,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppPalette.surface,
        selectedColor: AppPalette.accentTint,
        disabledColor: AppPalette.surfaceSunken,
        labelStyle: AppType.label,
        side: const BorderSide(color: AppPalette.border),
        shape: plainShape,
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
        checkmarkColor: AppPalette.accent,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppPalette.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: cardShape,
        titleTextStyle: AppType.heading.copyWith(fontSize: 20, height: 1.3),
        contentTextStyle: AppType.bodySmall,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppPalette.surface,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: AppPalette.surface,
        elevation: 0,
        modalElevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.md),
          ),
        ),
        showDragHandle: false,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppPalette.text,
        contentTextStyle: AppType.label.copyWith(color: AppPalette.background),
        actionTextColor: AppPalette.accentTint,
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        shape: plainShape,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: AppPalette.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 2,
        shape: cardShape,
        textStyle: AppType.label,
      ),
      dropdownMenuTheme: const DropdownMenuThemeData(textStyle: AppType.body),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppPalette.accent,
        linearTrackColor: AppPalette.surfaceSunken,
        circularTrackColor: Colors.transparent,
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? AppPalette.accent : null,
        ),
        side: const BorderSide(color: AppPalette.borderStrong, width: 1.5),
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.small),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? AppPalette.accent
              : AppPalette.borderStrong,
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? Colors.white
              : AppPalette.textSubtle,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? AppPalette.accent
              : AppPalette.surfaceSunken,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? AppPalette.accent
              : AppPalette.borderStrong,
        ),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: AppPalette.accent,
        selectionColor: AppPalette.accent.withValues(alpha: 0.18),
        selectionHandleColor: AppPalette.accent,
      ),
    );
  }
}
