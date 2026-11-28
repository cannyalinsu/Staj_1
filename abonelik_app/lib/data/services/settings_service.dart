import 'package:shared_preferences/shared_preferences.dart';

/// Küçük kullanıcı ayarlarını cihazda saklar.
class SettingsService {
  SettingsService(this._prefs);

  static const _themeModeKey = 'theme_mode';
  static const _languageKey = 'language';
  static const _currencyKey = 'main_currency';

  final SharedPreferencesAsync _prefs;

  /// 'light', 'dark' veya 'system'. Kayıt yoksa `null`.
  Future<String?> getThemeMode() => _prefs.getString(_themeModeKey);

  Future<void> setThemeMode(String value) =>
      _prefs.setString(_themeModeKey, value);

  /// 'tr', 'en', 'de'; telefonun dili kullanılacaksa `null`.
  Future<String?> getLanguage() => _prefs.getString(_languageKey);

  Future<void> setLanguage(String? value) => value == null
      ? _prefs.remove(_languageKey)
      : _prefs.setString(_languageKey, value);

  /// Özetin gösterildiği para birimi (ör. 'EUR'). Kayıt yoksa `null`.
  Future<String?> getMainCurrency() => _prefs.getString(_currencyKey);

  Future<void> setMainCurrency(String value) =>
      _prefs.setString(_currencyKey, value);
}
