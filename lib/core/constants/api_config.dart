/// Where the EduTrack backend runs.
///
/// Default is the live server on Render, so a build without
/// `--dart-define-from-file=.env` still works on a phone. For a local
/// server, build with e.g. `--dart-define=API_URL=http://192.168.0.105:3000/api`
/// (`http://10.0.2.2:3000/api` is "this computer" on the Android emulator).
class ApiConfig {
  ApiConfig._();

  static const String _apiUrlFromEnv = String.fromEnvironment('API_URL');

  /// An empty `API_URL=` in .env also falls back to the live server.
  static const String defaultBaseUrl = _apiUrlFromEnv == ''
      ? 'https://student-management-sg9w.onrender.com/api'
      : _apiUrlFromEnv;

  /// Sent as "X-API-Key" when the backend has API_KEY set.
  /// Comes from `.env` via `--dart-define-from-file=.env`.
  static const String apiKey = String.fromEnvironment('API_KEY');

  /// Phone-storage key where older versions kept an address typed in the
  /// (now removed) debug screen. Cleared on start.
  static const String storeKey = 'server_url';

  /// Render's free plan sleeps after ~15 idle minutes; the first request
  /// then waits about 50 seconds while it wakes up.
  static const Duration timeout = Duration(seconds: 75);

  /// Turns "192.168.0.5", "192.168.0.5:3000" or "http://x:3000/" into
  /// "http://x:3000/api".
  static String normalize(String input) {
    var s = input.trim();
    if (s.isEmpty) return defaultBaseUrl;
    if (!s.startsWith('http://') && !s.startsWith('https://')) s = 'http://$s';
    while (s.endsWith('/')) {
      s = s.substring(0, s.length - 1);
    }
    final uri = Uri.tryParse(s);
    if (uri != null && !uri.hasPort && uri.scheme == 'http') {
      s = uri.replace(port: 3000).toString();
      while (s.endsWith('/')) {
        s = s.substring(0, s.length - 1);
      }
    }
    if (!s.endsWith('/api')) s = '$s/api';
    return s;
  }
}
