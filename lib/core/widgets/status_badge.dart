import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

enum StatusTone { neutral, success, warning, danger, info }

/// Small tinted label with a dot. The only place status colours appear
/// besides alerts and validation.
class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    this.tone = StatusTone.neutral,
    this.showDot = true,
  });

  final String label;
  final StatusTone tone;
  final bool showDot;

  static (Color fg, Color bg) colorsFor(StatusTone tone) => switch (tone) {
    StatusTone.neutral => (AppPalette.textMuted, AppPalette.surfaceSunken),
    StatusTone.success => (AppPalette.success, AppPalette.successTint),
    StatusTone.warning => (AppPalette.warning, AppPalette.warningTint),
    StatusTone.danger => (AppPalette.danger, AppPalette.dangerTint),
    StatusTone.info => (AppPalette.info, AppPalette.infoTint),
  };

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = colorsFor(tone);
    return Semantics(
      label: 'Status: $label',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.xs,
          vertical: 2,
        ),
        decoration: BoxDecoration(color: bg, borderRadius: AppRadius.small),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showDot) ...[
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: AppType.caption.copyWith(
                color: fg,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
