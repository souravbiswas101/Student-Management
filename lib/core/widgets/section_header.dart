import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// Small label above a group of content, with an optional count and action.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.count,
    this.actionLabel,
    this.onAction,
    this.padding = const EdgeInsets.fromLTRB(
      AppSpace.xxs,
      AppSpace.lg,
      0,
      AppSpace.xs,
    ),
  });

  final String title;
  final int? count;
  final String? actionLabel;
  final VoidCallback? onAction;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text.rich(
                TextSpan(
                  text: title.toUpperCase(),
                  children: [
                    if (count != null)
                      TextSpan(
                        text: '  $count',
                        style: const TextStyle(
                          color: AppPalette.textSubtle,
                          fontFeatures: AppType.tabular,
                        ),
                      ),
                  ],
                ),
                style: AppType.overline,
              ),
            ),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, AppSizes.touchTarget),
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
                tapTargetSize: MaterialTapTargetSize.padded,
              ),
              child: Text(actionLabel!),
            ),
        ],
      ),
    );
  }
}
