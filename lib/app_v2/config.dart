/// Build-time settings, read from `.env` via `--dart-define-from-file=.env`.
class AppConfig {
  AppConfig._();

  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');

  /// Supabase → Project Settings → API Keys: the publishable key
  /// (sb_publishable_…) or, on older projects, the legacy anon key.
  static const supabaseKey = String.fromEnvironment('SUPABASE_KEY');

  /// Shown on the splash and login screens.
  static String get universityName =>
      _universityName.isEmpty ? 'Student Management System' : _universityName;
  static const _universityName = String.fromEnvironment('UNIVERSITY_NAME');

  /// Where Supabase sends password-reset links. Must also be listed in
  /// Supabase → Authentication → URL Configuration → Redirect URLs, and
  /// matches the intent-filter in AndroidManifest.xml.
  static const authRedirectUrl = 'com.edutrack.app://login-callback';

  /// The new (Supabase) app runs only when both values are set.
  static bool get isConfigured =>
      supabaseUrl.isNotEmpty && supabaseKey.isNotEmpty;
}
