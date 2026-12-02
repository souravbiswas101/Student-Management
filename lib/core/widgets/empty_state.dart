import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// Shown when a list has nothing in it yet. A small outlined icon, a plain
/// sentence, and optionally the one action that fixes it.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.lg,
          vertical: AppSpace.xl,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              StateIcon(icon: icon),
              const SizedBox(height: AppSpace.md),
              Text(title, textAlign: TextAlign.center, style: AppType.heading),
              if (message != null) ...[
                const SizedBox(height: AppSpace.xxs),
                Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: AppType.bodySmall,
                ),
              ],
              if (action != null) ...[
                const SizedBox(height: AppSpace.lg),
                action!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// 48px bordered square holding a 22px icon. Shared by empty/error states.
class StateIcon extends StatelessWidget {
  const StateIcon({
    super.key,
    required this.icon,
    this.color = AppPalette.textMuted,
  });

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: AppSizes.touchTarget,
      height: AppSizes.touchTarget,
      decoration: BoxDecoration(
        color: AppPalette.surface,
        borderRadius: AppRadius.card,
        border: Border.all(color: AppPalette.border),
      ),
      child: Icon(icon, size: AppSizes.icon, color: color),
    );
  }
}
