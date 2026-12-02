import 'dart:async';
import 'dart:ui';

import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'app_v2/bootstrap.dart';
import 'app_v2/config.dart';
import 'core/constants/api_config.dart';
import 'core/services/api_client.dart';
import 'core/services/debug_log.dart';
import 'core/services/key_value_store.dart';
import 'core/services/login_service.dart';
import 'core/services/notification_service.dart';
import 'data/repositories/app_repositories.dart';
import 'data/services/edutrack_api.dart';

Future<void> main() async {
  // New Supabase app (lib/app_v2) once SUPABASE_URL and SUPABASE_KEY
  // are in .env; until then the current EduTrack app below.
  if (AppConfig.isConfigured) return runSupabaseApp();

  final log = DebugLog.instance;

  // Catch every error (UI, async, plugins) into the in-app debug log.
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();

    FlutterError.onError = (details) {
      FlutterError.presentError(details);
      log.error(
        'Flutter',
        '${details.exceptionAsString()}\n${_stack(details.stack)}',
      );
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      log.error('Crash', '$error\n${_stack(stack)}');
      return true;
    };
    final printToConsole = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {
      printToConsole(message, wrapWidth: wrapWidth);
      if (message != null) log.info('print', message);
    };

    // Login is Firebase Authentication; data lives on the EduTrack server
    // (see backend/). The phone keeps the Firebase login and an offline
    // copy of the lists.
    final store = await SharedPrefsStore.create();
    log.attach(store);
    log.info('App', '──── App started ────');

    // Always the built-in server (an address saved by older versions'
    // debug screen is forgotten).
    await store.remove(ApiConfig.storeKey);
    // normalize(): an API_URL without the trailing /api (e.g. the bare
    // Render address) still works.
    final client = ApiClient(
      baseUrl: ApiConfig.normalize(ApiConfig.defaultBaseUrl),
    );
    log.info('Config', 'Server address: ${client.baseUrl}');

    try {
      await Firebase.initializeApp(options: FirebaseConfig.options);
    } catch (e, st) {
      log.error('Firebase', 'Init failed: $e\n${_stack(st)}');
    }

    final notifications = LocalNotificationService();
    try {
      await notifications.init();
    } catch (e, st) {
      log.warn('Notifications', 'Unavailable: $e\n${_stack(st)}');
    }

    runApp(
      EduTrackApp(
        store: store,
        api: EduTrackApi(client),
        repositories: AppRepositories.api(client, cache: store),
        notifications: notifications,
        login: FirebaseLoginService(),
      ),
    );
  }, (error, stack) => log.error('Crash', '$error\n${_stack(stack)}'));
}

/// First lines of a stack trace are enough to find the place.
String _stack(StackTrace? st) =>
    (st?.toString() ?? '').split('\n').take(8).join('\n');
