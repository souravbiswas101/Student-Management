import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../data/supabase/models/models.dart';
import '../../../providers.dart';
import '../../auth/auth_controller.dart';

/// Server-side search. Dropped as soon as no screen shows the query.
final searchResultsProvider = FutureProvider.autoDispose
    .family<SearchResults, String>(
      (ref, query) => ref.watch(repositoriesProvider).student.search(query),
    );

final teacherOverviewProvider = FutureProvider.family<TeacherOverview?, String>(
  (ref, id) => ref.watch(repositoriesProvider).student.teacher(id),
);

final recentSearchesProvider = NotifierProvider<RecentSearches, List<String>>(
  RecentSearches.new,
);

/// The last few searches, kept on the phone (cleared on sign-out).
class RecentSearches extends Notifier<List<String>> {
  static const max = 8;

  String get _key =>
      'recent_searches.${ref.read(currentProfileProvider)?.id ?? 'none'}';

  @override
  List<String> build() {
    ref.watch(currentProfileProvider);
    final saved = ref.read(jsonCacheProvider).read(_key)?.data['items'];
    return [for (final s in saved as List? ?? const []) s as String];
  }

  Future<void> add(String term) async {
    final t = term.trim();
    if (t.length < 2) return;
    state = [
      t,
      ...state.where((s) => s.toLowerCase() != t.toLowerCase()),
    ].take(max).toList();
    await ref.read(jsonCacheProvider).write(_key, {'items': state});
  }

  Future<void> clear() async {
    state = const [];
    await ref.read(jsonCacheProvider).write(_key, {'items': <String>[]});
  }
}
