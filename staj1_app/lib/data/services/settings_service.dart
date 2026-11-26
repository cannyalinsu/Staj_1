import 'package:shared_preferences/shared_preferences.dart';

/// Küçük kullanıcı ayarlarını (tema gibi) cihazda saklar.
class SettingsService {
  SettingsService(this._prefs);

  static const _themeModeKey = 'theme_mode';

  final SharedPreferencesAsync _prefs;

  /// 'light', 'dark' veya 'system'. Kayıt yoksa `null`.
  Future<String?> getThemeMode() => _prefs.getString(_themeModeKey);

  Future<void> setThemeMode(String value) =>
      _prefs.setString(_themeModeKey, value);
}
