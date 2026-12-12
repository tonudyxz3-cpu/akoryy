/// Конфигурация окружения. Значения передаются при сборке:
///   flutter run --dart-define-from-file=.env
///   flutter build apk --dart-define-from-file=.env
///
/// В клиент попадает только публичный anon key — он безопасен при включённом RLS.
/// Ключ service_role НИКОГДА не должен попадать в приложение.
class Env {
  static const String _defaultSupabaseUrl =
      'https://womlowmzxechnrrfpjud.supabase.co';
  static const String _defaultSupabaseAnonKey =
      'sb_publishable_o93-PIX2huAqR7gc8RiRig_Xb2m_v5n';

  static const String _envSupabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String _envSupabaseAnonKey =
      String.fromEnvironment('SUPABASE_ANON_KEY');

  static const String supabaseUrl =
      _envSupabaseUrl != '' ? _envSupabaseUrl : _defaultSupabaseUrl;
  static const String supabaseAnonKey =
      _envSupabaseAnonKey != '' ? _envSupabaseAnonKey : _defaultSupabaseAnonKey;

  static bool get isSupabaseConfigured =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
}
