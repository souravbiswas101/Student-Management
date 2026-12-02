import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

enum AppButtonVariant {
  /// Filled bottle green. One per screen area, for the main action.
  primary,

  /// White with a hairline border. Secondary actions.
  secondary,

  /// Text only. Low-emphasis actions (Cancel, See all).
  tertiary,

  /// Filled red. Only for destructive confirmations.
  danger,
}

/// The app's only button. 48px tall, radius 8, no shadow.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.icon,
    this.loading = false,
    this.expand = false,
  });

  const AppButton.secondary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.expand = false,
  }) : variant = AppButtonVariant.secondary;

  const AppButton.tertiary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.expand = false,
  }) : variant = AppButtonVariant.tertiary;

  const AppButton.danger({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.expand = false,
  }) : variant = AppButtonVariant.danger;

  final String label;

  /// Null disables the button.
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final IconData? icon;

  /// Shows a spinner and ignores taps, keeping the button's width.
  final bool loading;

  /// Fill the available width.
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final fg = switch (variant) {
      AppButtonVariant.primary ||
      AppButtonVariant.danger => AppPalette.textOnAccent,
      AppButtonVariant.secondary => AppPalette.text,
      AppButtonVariant.tertiary => AppPalette.accent,
    };

    final child = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (loading)
          SizedBox.square(
            dimension: AppSizes.iconSmall,
            child: CircularProgressIndicator(strokeWidth: 2, color: fg),
          )
        else if (icon != null)
          Icon(icon, size: AppSizes.iconSmall),
        if (loading || icon != null) const SizedBox(width: AppSpace.xs),
        Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
      ],
    );

    final onTap = loading ? () {} : onPressed;
    final Widget button = switch (variant) {
      AppButtonVariant.primary => FilledButton(onPressed: onTap, child: child),
      AppButtonVariant.danger => FilledButton(
        onPressed: onTap,
        style: FilledButton.styleFrom(
          backgroundColor: AppPalette.danger,
          foregroundColor: Colors.white,
        ),
        child: child,
      ),
      AppButtonVariant.secondary => OutlinedButton(
        onPressed: onTap,
        child: child,
      ),
      AppButtonVariant.tertiary => TextButton(onPressed: onTap, child: child),
    };

    return Semantics(
      button: true,
      enabled: onPressed != null && !loading,
      child: expand ? SizedBox(width: double.infinity, child: button) : button,
    );
  }
}
