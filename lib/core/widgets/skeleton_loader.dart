import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// Placeholder shapes while data loads. They pulse in opacity (no shimmer
/// gradient). Wrap any layout of [SkeletonBox]es in [SkeletonLoader] so they
/// share one animation.
class SkeletonLoader extends StatefulWidget {
  const SkeletonLoader({super.key, required this.child});

  /// A list of tile-shaped placeholders inside a bordered group.
  static Widget list({int count = 4}) => SkeletonLoader(
    child: Container(
      decoration: BoxDecoration(
        color: AppPalette.surface,
        borderRadius: AppRadius.card,
        border: Border.all(color: AppPalette.border),
      ),
      child: Column(
        children: [
          for (var i = 0; i < count; i++) ...[
            if (i > 0) const Divider(indent: AppSpace.md),
            const _TileSkeleton(),
          ],
        ],
      ),
    ),
  );

  /// A card-shaped placeholder (heading + two lines).
  static Widget card() => SkeletonLoader(
    child: Container(
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: AppPalette.surface,
        borderRadius: AppRadius.card,
        border: Border.all(color: AppPalette.border),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SkeletonBox(width: 140, height: 16),
          SizedBox(height: AppSpace.sm),
          SkeletonBox(height: 12),
          SizedBox(height: AppSpace.xs),
          SkeletonBox(width: 200, height: 12),
        ],
      ),
    ),
  );

  final Widget child;

  @override
  State<SkeletonLoader> createState() => _SkeletonLoaderState();
}

class _SkeletonLoaderState extends State<SkeletonLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Semantics(
      label: 'Loading',
      excludeSemantics: true,
      child: reduceMotion
          ? widget.child
          : FadeTransition(
              opacity: Tween<double>(
                begin: 1,
                end: 0.45,
              ).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut)),
              child: widget.child,
            ),
    );
  }
}

/// One grey block. Width null = fill.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    this.width,
    this.height = 12,
    this.circle = false,
  });

  final double? width;
  final double height;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: circle ? height : width,
      height: height,
      decoration: BoxDecoration(
        color: AppPalette.surfaceSunken,
        shape: circle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: circle ? null : AppRadius.small,
      ),
    );
  }
}

class _TileSkeleton extends StatelessWidget {
  const _TileSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(
        horizontal: AppSpace.md,
        vertical: AppSpace.sm,
      ),
      child: Row(
        children: [
          SkeletonBox(height: AppSizes.avatar, circle: true),
          SizedBox(width: AppSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FractionallySizedBox(
                  widthFactor: 0.6,
                  child: SkeletonBox(height: 14),
                ),
                SizedBox(height: AppSpace.xs),
                FractionallySizedBox(
                  widthFactor: 0.4,
                  child: SkeletonBox(height: 10),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
