import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/supabase/repositories/repositories.dart';
import 'app.dart';
import 'config.dart';
import 'core/json_cache.dart';
import 'features/auth/auth_controller.dart';
import 'features/auth/auth_gateway.dart';
import 'features/auth/profile_cache.dart';
import 'providers.dart';

/// Starts the Supabase version of the app. supabase_flutter saves the
/// session on the phone, so the user stays signed in after a restart.
Future<void> runSupabaseApp() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    publishableKey: AppConfig.supabaseKey,
  );
  final client = Supabase.instance.client;
  final prefs = await SharedPreferences.getInstance();
  final cache = SharedPrefsProfileCache(prefs);

  runApp(
    ProviderScope(
      overrides: [
        authGatewayProvider.overrideWithValue(SupabaseAuthGateway(client)),
        profileCacheProvider.overrideWithValue(cache),
        jsonCacheProvider.overrideWithValue(SharedPrefsJsonCache(prefs)),
        repositoriesProvider.overrideWithValue(SupabaseRepositories(client)),
      ],
      child: const StudentManagementApp(),
    ),
  );
}
