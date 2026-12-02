import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/supabase/models/models.dart';
import '../../core/formatting.dart';
import '../../providers.dart';
import '../student/overview/student_overview_provider.dart';

/// One notice. Falls back to the saved overview copy when offline.
final noticeProvider = FutureProvider.family<Notice?, String>((ref, id) async {
  try {
    return await ref.watch(repositoriesProvider).notices.byId(id);
  } on NetworkException {
    final saved = ref.read(studentOverviewProvider).value?.data.notices;
    final match = saved?.where((n) => n.id == id);
    if (match == null || match.isEmpty) rethrow;
    return match.first;
  }
});

class NoticeDetailScreen extends ConsumerWidget {
  const NoticeDetailScreen({super.key, required this.noticeId});

  final String noticeId;

  Future<void> _open(BuildContext context, WidgetRef ref, Notice n) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final url = await ref.read(repositoriesProvider).notices.attachmentUrl(n);
      final ok = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!ok) throw const AppException('No app on this phone can open it.');
    } on AppException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notice = ref.watch(noticeProvider(noticeId));
    return Scaffold(
      appBar: AppBar(title: const Text('Notice')),
      body: switch (notice) {
        AsyncValue(hasValue: true, value: final n?) => ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.screen,
            AppSpace.lg,
            AppSpace.screen,
            AppSpace.xxl,
          ),
          children: [
            Wrap(
              spacing: AppSpace.xs,
              runSpacing: AppSpace.xs,
              children: [
                if (n.isPinned)
                  const StatusBadge(
                    label: 'Pinned',
                    tone: StatusTone.warning,
                    showDot: false,
                  ),
                StatusBadge(
                  label: n.category[0].toUpperCase() + n.category.substring(1),
                  showDot: false,
                ),
                if (n.departmentId == null)
                  const StatusBadge(label: 'University-wide', showDot: false),
              ],
            ),
            const SizedBox(height: AppSpace.sm),
            Text(n.title, style: AppType.title),
            if (n.publishedAt != null) ...[
              const SizedBox(height: AppSpace.xxs),
              Text(longDate(n.publishedAt!), style: AppType.caption),
            ],
            const SizedBox(height: AppSpace.lg),
            if (n.body.isNotEmpty) SelectableText(n.body, style: AppType.body),
            if (n.attachmentPath != null) ...[
              const SizedBox(height: AppSpace.lg),
              AppButton.secondary(
                label: 'Open attachment',
                icon: LucideIcons.paperclip,
                expand: true,
                onPressed: () => _open(context, ref, n),
              ),
            ],
          ],
        ),
        AsyncValue(hasValue: true) => const EmptyState(
          icon: LucideIcons.megaphone,
          title: 'Notice not found',
          message: 'It may have been removed.',
        ),
        AsyncError(:final error) => ErrorState(
          title: 'Couldn\'t load this notice',
          message: '$error',
          onRetry: () => ref.invalidate(noticeProvider(noticeId)),
        ),
        _ => Padding(
          padding: const EdgeInsets.all(AppSpace.screen),
          child: SkeletonLoader.card(),
        ),
      },
    );
  }
}
