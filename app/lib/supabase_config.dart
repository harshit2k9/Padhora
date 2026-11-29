/// Fill these two values from your Supabase project:
/// Dashboard → Project Settings → API → Project URL and anon/public key.
///
/// You can either paste them below, or pass them at build time:
///   flutter build apk --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
class SupabaseConfig {
  static const String url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'YOUR_SUPABASE_URL',
  );

  static const String anonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'YOUR_SUPABASE_ANON_KEY',
  );

  static bool get isConfigured =>
      url.startsWith('http') &&
      anonKey.length > 40 &&
      !anonKey.contains('YOUR_');
}
