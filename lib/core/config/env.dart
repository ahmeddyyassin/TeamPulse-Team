/// Shared file: changes need team approval.
///
/// The Supabase settings the app connects with. They are not written in the
/// code: they come from env.json when the app starts:
///
///   flutter run --dart-define-from-file=env.json
///
/// Create env.json by copying env.example.json and filling in the
/// publishable key (README.md, "First-time setup"). env.json is git-ignored.
/// The publishable key is meant to be public; the database rules protect the data.
class Env {
  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String supabasePublishableKey =
      String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  /// False when the app was started without env.json (or with empty values).
  static bool get isConfigured =>
      supabaseUrl.isNotEmpty && supabasePublishableKey.isNotEmpty;
}
