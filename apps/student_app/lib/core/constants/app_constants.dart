class AppEnv {
  const AppEnv._();

  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://cbhrrxijjjejrxiogudv.supabase.co',
  );

  static const supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'sb_publishable_909TGp5C7eyAvSAsQ64bIA_ZRCfB13m',
  );

  static const bool useMockBackend = false;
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
