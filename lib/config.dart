/// Build-time configuration. Pass with --dart-define-from-file=env.json
/// (see env.example.json). Nothing secret lives here: the Supabase publishable
/// key is public by design and the database is protected by row level security.
class Config {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  /// Publishable key (sb_publishable_...) or legacy anon key.
  static const supabaseKey = String.fromEnvironment('SUPABASE_KEY');

  /// OAuth client id of type "Web application" from Google Cloud. Supabase
  /// verifies the ID token against it.
  static const googleWebClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');

  /// Key with only "Places API (New)" enabled. Optional: without it the
  /// Places zone mode is hidden and Distance zones still work.
  static const placesApiKey = String.fromEnvironment('PLACES_API_KEY');

  /// If the Places key is restricted to the Android app, Google needs these.
  static const androidPackage = String.fromEnvironment('ANDROID_PACKAGE', defaultValue: 'app.zonez.zonez');
  static const androidCertSha1 = String.fromEnvironment('ANDROID_CERT_SHA1');

  static bool get isConfigured => supabaseUrl.isNotEmpty && supabaseKey.isNotEmpty;
}
