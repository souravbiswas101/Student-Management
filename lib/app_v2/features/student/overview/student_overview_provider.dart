import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/app_exception.dart';
import '../../../../data/supabase/models/models.dart';
import '../../../providers.dart';
import '../../auth/auth_controller.dart';

class OverviewState {
  const OverviewState(this.data, {required this.savedAt, this.offline = false});

  final StudentOverview data;

  /// When this data came from the server.
  final DateTime savedAt;

  /// Shown from the copy on the phone because the server was unreachable.
  final bool offline;
}

/// Student home data: fresh from the server, or the saved copy when offline.
final studentOverviewProvider = FutureProvider<OverviewState>((ref) async {
  final profile = ref.watch(currentProfileProvider);
  if (profile == null) throw StateError('Not signed in');
  final repos = ref.watch(repositoriesProvider);
  final cache = ref.watch(jsonCacheProvider);
  final now = ref.watch(clockProvider)();
  final key = 'student_overview.${profile.id}';

  try {
    final raw =
        await repos.student.overview(now) ??
        {'name': profile.name}; // no profile row: show an empty home
    await cache.write(key, raw);
    return OverviewState(StudentOverview.fromJson(raw), savedAt: now);
  } on NetworkException {
    final saved = cache.read(key);
    if (saved == null) rethrow;
    return OverviewState(
      StudentOverview.fromJson(saved.data),
      savedAt: saved.savedAt,
      offline: true,
    );
  }
});
