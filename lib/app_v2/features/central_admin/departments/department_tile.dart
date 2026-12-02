import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/supabase/models/models.dart';

/// Department code in a small bordered box (list leading).
class DepartmentCodeBox extends StatelessWidget {
  const DepartmentCodeBox(this.code, {super.key});

  final String code;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 48),
      height: AppSizes.avatar,
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppPalette.accentTint,
        borderRadius: AppRadius.card,
      ),
      child: Text(
        code,
        style: AppType.caption.copyWith(
          color: AppPalette.accent,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

/// Name, code, student count and lab admin (or an amber "No lab admin").
class DepartmentTile extends StatelessWidget {
  const DepartmentTile({super.key, required this.summary, required this.onTap});

  final DepartmentSummary summary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = summary;
    final admins = s.labAdmins.map((a) => a.name).join(', ');
    return AppListTile(
      leading: DepartmentCodeBox(s.code),
      title: s.name,
      subtitle: [
        pluralCount(s.studentCount, 'student'),
        if (s.hasLabAdmin) admins,
      ].join(' · '),
      onTap: onTap,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!s.hasLabAdmin)
            const StatusBadge(label: 'No lab admin', tone: StatusTone.warning),
          const SizedBox(width: AppSpace.xxs),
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
