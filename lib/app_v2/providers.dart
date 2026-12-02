import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/supabase/repositories/repositories.dart';
import 'core/json_cache.dart';

/// Data access for every table. Overridden in bootstrap with the real
/// Supabase client (and in tests with fakes).
final repositoriesProvider = Provider<SupabaseRepositories>(
  (_) => throw UnimplementedError('repositoriesProvider must be overridden'),
);

/// Saved server answers for offline use. Overridden in bootstrap and tests.
final jsonCacheProvider = Provider<JsonCache>(
  (_) => throw UnimplementedError('jsonCacheProvider must be overridden'),
);

/// "Now", replaceable in tests.
final clockProvider = Provider<DateTime Function()>((_) => DateTime.now);
