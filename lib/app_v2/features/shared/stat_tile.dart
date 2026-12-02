import 'package:material_ui/material_ui.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';

/// A number with a label, e.g. "Students 412".
class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.label,
    required this.value,
    this.onTap,
  });

  final String label;

  /// Null while loading.
  final int? value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$label: ${value ?? 'loading'}',
      excludeSemantics: true,
      child: AppCard(
        onTap: onTap,
        padding: const EdgeInsets.all(AppSpace.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: AppType.caption,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: AppSpace.xxs),
            if (value == null)
              const SkeletonLoader(child: SkeletonBox(width: 40, height: 26))
            else
              Text(
                '$value',
                style: AppType.heading.copyWith(
                  fontSize: 26,
                  height: 32 / 26,
                  fontFeatures: AppType.tabular,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
