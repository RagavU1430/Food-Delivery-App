class AppEnv {
  const AppEnv._();

  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: '',
  );

  static const supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: '',
  );

  static const useMockBackendFlag = bool.fromEnvironment(
    'USE_MOCK_BACKEND',
    defaultValue: true,
  );

  static bool get useMockBackend =>
      useMockBackendFlag || supabaseUrl.isEmpty || supabaseAnonKey.isEmpty;
}

class AppConstants {
  const AppConstants._();

  static const appName = 'PG Food';
  static const countryCode = '+91';
  static const otpLength = 6;
  static const otpExpirySeconds = 300;
  static const otpResendCooldownSeconds = 30;
  static const supportPhone = '+91 90000 00000';
}
