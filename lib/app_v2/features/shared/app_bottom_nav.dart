import 'package:material_ui/material_ui.dart';

import '../../../core/theme/theme.dart';

class BottomNavItem {
  const BottomNavItem(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// The app's bottom bar: white, 1px top border, icon + small label.
/// The active item is accent green with a 2px line above its icon.
/// No pill, no blur, no shadow.
class AppBottomNav extends StatelessWidget {
  const AppBottomNav({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onSelect,
  });

  final List<BottomNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onSelect;

  static const double height = 60;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppPalette.surface,
        border: Border(
          top: BorderSide(color: AppPalette.border, width: AppSizes.hairline),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: height,
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: _NavButton(
                    item: items[i],
                    selected: i == currentIndex,
                    position: '${i + 1} of ${items.length}',
                    onTap: () => onSelect(i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.item,
    required this.selected,
    required this.position,
    required this.onTap,
  });

  final BottomNavItem item;
  final bool selected;
  final String position;
  final VoidCallback onTap;

  static const _duration = Duration(milliseconds: 160);

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppPalette.accent : AppPalette.textMuted;
    return Semantics(
      button: true,
      selected: selected,
      label: '${item.label}, tab $position',
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        containedInkWell: true,
        highlightShape: BoxShape.rectangle,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // 2px indicator line above the icon (active item only).
            AnimatedContainer(
              key: selected ? const ValueKey('nav-indicator') : null,
              duration: _duration,
              curve: Curves.easeOut,
              width: selected ? 24 : 0,
              height: 2,
              decoration: const BoxDecoration(
                color: AppPalette.accent,
                borderRadius: BorderRadius.all(Radius.circular(1)),
              ),
            ),
            const SizedBox(height: 6),
            Icon(item.icon, size: AppSizes.icon, color: color),
            const SizedBox(height: 4),
            AnimatedDefaultTextStyle(
              duration: _duration,
              style: AppType.caption.copyWith(
                color: color,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                height: 1.2,
              ),
              child: Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
