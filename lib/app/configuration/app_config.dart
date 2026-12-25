// lib/app/configuration/app_config.dart
// Konfigurasi runtime BlastSafe 2.0.
// Tidak ada service role key, AI API key, atau secret backend di sisi client.

class AppConfig {
  const AppConfig._();

  // Supabase URL & public anon key dapat disuntikkan via --dart-define.
  // Fallback sementara mempertahankan koneksi existing agar app tidak rusak.
  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://coniuymxbmntkzwxdfez.supabase.co',
  );

  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue:
        'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImNvbml1eW14Ym1udGt6d3hkZmV6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzgwNDM0NjMsImV4cCI6MjA5MzYxOTQ2M30.4XDhSqlOQRzt0giVdQKA5Ic0EGyAhWLg0fXJ_VsK0m4',
  );

  // Feature flags jujur: default false sampai integrasi eksternal dikonfigurasi.
  static const bool aiModerationEnabled = bool.fromEnvironment(
    'FEATURE_AI_MODERATION_ENABLED',
    defaultValue: false,
  );

  static const bool googleAuthEnabled = bool.fromEnvironment(
    'FEATURE_GOOGLE_AUTH_ENABLED',
    defaultValue: false,
  );

  static const bool phoneOtpEnabled = bool.fromEnvironment(
    'FEATURE_PHONE_OTP_ENABLED',
    defaultValue: false,
  );

  static const bool pushFcmEnabled = bool.fromEnvironment(
    'FEATURE_PUSH_FCM_ENABLED',
    defaultValue: false,
  );

  // Aturan tetap dari APP_REQUIREMENTS.md
  static const double nearbyNotificationRadiusKm = 5.0;
  static const int staleWeatherReportHours = 3;
  static const double shelterAlmostFullThreshold = 0.8;
}
