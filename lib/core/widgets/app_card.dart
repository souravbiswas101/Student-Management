import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// White surface, 1px hairline border, radius 8, no shadow.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(AppSpace.md),
    this.color = AppPalette.surface,
    this.borderColor = AppPalette.border,
  });

  /// A card with no inner padding, for lists of tiles separated by dividers.
  const AppCard.flush({
    super.key,
    required this.child,
    this.onTap,
    this.color = AppPalette.surface,
    this.borderColor = AppPalette.border,
  }) : padding = EdgeInsets.zero;

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final Color color;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.card,
        side: BorderSide(color: borderColor, width: AppSizes.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}
