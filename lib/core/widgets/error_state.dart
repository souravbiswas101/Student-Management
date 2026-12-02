import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';
import 'app_button.dart';
import 'empty_state.dart';

/// Full-area error with a retry. Say what failed and what to do, in plain
/// words; put technical detail in [details] (shown small, selectable).
class ErrorState extends StatelessWidget {
  const ErrorState({
    super.key,
    this.title = 'Couldn\'t load this page',
    this.message = 'Check your connection and try again.',
    this.details,
    this.onRetry,
    this.retryLabel = 'Try again',
  });

  final String title;
  final String message;
  final String? details;
  final VoidCallback? onRetry;
  final String retryLabel;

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
              const StateIcon(
                icon: LucideIcons.circleAlert,
                color: AppPalette.danger,
              ),
              const SizedBox(height: AppSpace.md),
              Text(title, textAlign: TextAlign.center, style: AppType.heading),
              const SizedBox(height: AppSpace.xxs),
              Text(
                message,
                textAlign: TextAlign.center,
                style: AppType.bodySmall,
              ),
              if (details != null) ...[
                const SizedBox(height: AppSpace.sm),
                SelectableText(
                  details!,
                  textAlign: TextAlign.center,
                  style: AppType.caption.copyWith(color: AppPalette.textSubtle),
                ),
              ],
              if (onRetry != null) ...[
                const SizedBox(height: AppSpace.lg),
                AppButton.secondary(
                  label: retryLabel,
                  icon: LucideIcons.refreshCw,
                  onPressed: onRetry,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Inline alert for use inside forms and cards (not full screen).
class InlineAlert extends StatelessWidget {
  const InlineAlert({
    super.key,
    required this.message,
    this.tone = InlineAlertTone.danger,
  });

  final String message;
  final InlineAlertTone tone;

  @override
  Widget build(BuildContext context) {
    final (fg, bg, icon) = switch (tone) {
      InlineAlertTone.danger => (
        AppPalette.danger,
        AppPalette.dangerTint,
        LucideIcons.circleAlert,
      ),
      InlineAlertTone.warning => (
        AppPalette.warning,
        AppPalette.warningTint,
        LucideIcons.triangleAlert,
      ),
      InlineAlertTone.info => (
        AppPalette.info,
        AppPalette.infoTint,
        LucideIcons.info,
      ),
      InlineAlertTone.success => (
        AppPalette.success,
        AppPalette.successTint,
        LucideIcons.circleCheck,
      ),
    };
    return Container(
      padding: const EdgeInsets.all(AppSpace.sm),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: AppRadius.card,
        border: Border.all(color: fg.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: AppSizes.iconSmall, color: fg),
          const SizedBox(width: AppSpace.xs),
          Expanded(
            child: Text(message, style: AppType.bodySmall.copyWith(color: fg)),
          ),
        ],
      ),
    );
  }
}

enum InlineAlertTone { danger, warning, info, success }
