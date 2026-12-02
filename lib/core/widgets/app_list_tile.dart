import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// Base row: optional leading, title, subtitle, trailing. Min height 56.
///
/// Variants below cover the common cases:
/// - [AppNavTile]: opens another screen (chevron).
/// - [AppPersonTile]: a person with a monogram avatar.
/// - [AppKeyValueTile]: a read-only label and value.
/// - [AppSwitchTile]: a setting with a switch.
/// Group several in [AppTileGroup] for a bordered list with dividers.
class AppListTile extends StatelessWidget {
  const AppListTile({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.dense = false,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// Single-line rows (48 instead of 56 min height).
  final bool dense;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: dense ? AppSizes.touchTarget : 56,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.md,
            vertical: AppSpace.sm - 2,
          ),
          child: Row(
            children: [
              if (leading != null) ...[
                leading!,
                const SizedBox(width: AppSpace.sm),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: AppType.label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: AppType.caption,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: AppSpace.sm),
                trailing!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Icon in a 40px sunken square, used as a tile's leading.
class TileIcon extends StatelessWidget {
  const TileIcon(this.icon, {super.key, this.color = AppPalette.textMuted});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: AppSizes.avatar,
      height: AppSizes.avatar,
      decoration: const BoxDecoration(
        color: AppPalette.surfaceSunken,
        borderRadius: AppRadius.card,
      ),
      child: Icon(icon, size: AppSizes.icon, color: color),
    );
  }
}

/// Initials in a neutral circle. No random colours.
class MonogramAvatar extends StatelessWidget {
  const MonogramAvatar(this.name, {super.key, this.size = AppSizes.avatar});

  final String name;
  final double size;

  static String initialsOf(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    final first = parts.first[0];
    final last = parts.length > 1 ? parts.last[0] : '';
    return (first + last).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppPalette.accentTint,
        shape: BoxShape.circle,
        border: Border.all(color: AppPalette.border),
      ),
      child: Text(
        initialsOf(name),
        style: AppType.label.copyWith(
          color: AppPalette.accent,
          fontWeight: FontWeight.w600,
          fontSize: size * 0.35,
        ),
      ),
    );
  }
}

class AppNavTile extends StatelessWidget {
  const AppNavTile({
    super.key,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.icon,
    this.value,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;

  /// Short current value shown before the chevron (e.g. "Semester 3").
  final String? value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppListTile(
      title: title,
      subtitle: subtitle,
      onTap: onTap,
      leading: icon == null ? null : TileIcon(icon!),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (value != null) ...[
            Text(value!, style: AppType.bodySmall),
            const SizedBox(width: AppSpace.xxs),
          ],
          const Icon(
            LucideIcons.chevronRight,
            size: AppSizes.iconSmall,
            color: AppPalette.textSubtle,
          ),
        ],
      ),
    );
  }
}

class AppPersonTile extends StatelessWidget {
  const AppPersonTile({
    super.key,
    required this.name,
    this.detail,
    this.trailing,
    this.onTap,
  });

  final String name;

  /// e.g. "Roll 2021-PSY-014 · Semester 5"
  final String? detail;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return AppListTile(
      title: name,
      subtitle: detail,
      leading: MonogramAvatar(name),
      trailing: trailing,
      onTap: onTap,
    );
  }
}

class AppKeyValueTile extends StatelessWidget {
  const AppKeyValueTile({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSizes.touchTarget),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.md,
          vertical: AppSpace.sm,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 2, child: Text(label, style: AppType.bodySmall)),
            const SizedBox(width: AppSpace.md),
            Expanded(
              flex: 3,
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: AppType.label.copyWith(fontFeatures: AppType.tabular),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AppSwitchTile extends StatelessWidget {
  const AppSwitchTile({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: AppListTile(
        title: title,
        subtitle: subtitle,
        onTap: onChanged == null ? null : () => onChanged!(!value),
        trailing: Switch(value: value, onChanged: onChanged),
      ),
    );
  }
}

/// Bordered card holding tiles separated by hairlines.
class AppTileGroup extends StatelessWidget {
  const AppTileGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppPalette.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: AppRadius.card,
        side: BorderSide(color: AppPalette.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const Divider(indent: AppSpace.md),
            children[i],
          ],
        ],
      ),
    );
  }
}
