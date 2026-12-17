class ApiConstants {
  static const String aladhanBase = 'https://api.aladhan.com/v1';
  static const String quranApiBase = 'https://api.alquran.cloud/v1';
  static const String hadithApiBase = 'https://hadithapi.com/api';
  static const String azkarApiBase = '';
  static const String sunnahApiBase = '';
  static const String azkarMorningApiBase =
      'https://ahegazy.github.io/muslimKit/json/azkar_sabah.json';
  static const String azkarMassaApiBase =
      'https://ahegazy.github.io/muslimKit/json/azkar_massa.json';
  static const String azkarPostPrayerApiBase =
      'https://ahegazy.github.io/muslimKit/json/PostPrayer_azkar.json';
  static const String supabaseUrl = '';
  static const String supabaseAnonKey = '';
  static const geoapifyApiKey = String.fromEnvironment('GEOAPIFY_API_KEY');
  static const List<String> overpassEndpoints = [
    'https://overpass.openstreetmap.fr/api/interpreter',
    'https://overpass-api.de/api/interpreter',
  ];
  static const String hadithApiKey =
      r'$2y$10$gYajnvjKzd9WvoYtnoZRHKLnl8VNwoblO18BdFTsugLsqbWlMS';
}
