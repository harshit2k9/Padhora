/// Put your Supabase project details here.
///
/// Supabase dashboard → **Project Settings → API Keys → Publishable and
/// secret API keys** tab. Copy the **publishable** key — it starts with
/// `sb_publishable_`.
///
/// The publishable key is meant to ship inside the app: Row Level Security
/// decides what it can read or write. Never put the **secret** key
/// (`sb_secret_...`) in the app — it bypasses every policy and belongs only
/// in a backend.
///
/// Older projects may still show the legacy JWT `anon` key. That key works
/// here too, but Supabase is retiring it, so use the publishable key if your
/// project has one.
///
/// Or leave this file untouched and pass the values at build time:
///   flutter build apk --release \
///     --dart-define=SUPABASE_URL=https://xxxxxxxx.supabase.co \
///     --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_xxxxxxxx
class SupabaseConfig {
  static const String url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://bwllqdzalcuhadsxxjzs.supabase.co',
  );

  /// Publishable key (`sb_publishable_…`), or a legacy `anon` JWT.
  static const String publishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
      defaultValue: 'sb_publishable_BeHfjeWSQoL1zDsNg3df1A_hn8XBkRu',
    ),
  );

  static bool get isConfigured =>
      url.startsWith('http') &&
      publishableKey.length > 20 &&
      !publishableKey.contains('YOUR_');
}
