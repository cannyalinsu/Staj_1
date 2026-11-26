import '../../../data/services/settings_service.dart';
import '../../../domain/models/drawing.dart';

/// Yeni çizimlerin hangi kağıtla başlayacağını hatırlar:
/// kullanıcının en son seçtiği kağıt türü.
class PaperPreference {
  PaperPreference({required this._settings});

  final SettingsService _settings;

  PaperStyle _value = PaperStyle.lined;
  PaperStyle get value => _value;

  /// Kaydedilmiş tercihi okur. Uygulama açılırken bir kez çağrılır.
  Future<void> load() async {
    final saved = await _settings.getPaperStyle();
    _value = PaperStyle.values.firstWhere(
      (p) => p.name == saved,
      orElse: () => PaperStyle.lined,
    );
  }

  void set(PaperStyle value) {
    _value = value;
    _settings.setPaperStyle(value.name);
  }
}
