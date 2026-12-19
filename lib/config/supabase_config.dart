class SupabaseConfig {
  /// Supabase loyihangiz manzili (masalan: 'https://xxxx.supabase.co')
  /// Build paytida `--dart-define=SUPABASE_URL=...` bilan ham berish mumkin.
  static const String url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: '',
  );

  /// Supabase loyihangizning `anon` (public) kaliti
  /// Build paytida `--dart-define=SUPABASE_ANON_KEY=...` bilan ham berish mumkin.
  static const String anonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: '',
  );

  static bool get isConfigured =>
      url.trim().isNotEmpty && anonKey.trim().isNotEmpty;
}
