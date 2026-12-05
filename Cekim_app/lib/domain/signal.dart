/// Sinyal seviyeleri. Eşikler yaygın kullanılan değerler:
/// -55 ve üstü her şeye yeter, -67 görüntülü arama/yayın için alt sınır.
enum SignalLevel {
  excellent('Mükemmel', 'Her şey akar: 4K yayın, oyun, görüntülü arama.'),
  good('İyi', 'Yayın ve görüntülü arama sorunsuz.'),
  weak('Zayıf', 'Gezinme olur, görüntülü aramada takılma başlar.'),
  poor('Çok zayıf', 'Bağlantı kopabilir. Bu nokta güçlendirici ister.');

  const SignalLevel(this.label, this.meaning);
  final String label;
  final String meaning;

  static SignalLevel of(double rssi) {
    if (rssi >= -55) return excellent;
    if (rssi >= -67) return good;
    if (rssi >= -75) return weak;
    return poor;
  }

  bool get isOk => this == excellent || this == good;
}

/// "İyi çekiyor" sayılan alt sınır.
const okThreshold = -67.0;

/// Isı ölçeğinin uçları (dBm).
const scaleMin = -90.0;
const scaleMax = -40.0;

String dbm(double v) => '${v.round()} dBm';

String band(int? mhz) {
  if (mhz == null || mhz <= 0) return '';
  if (mhz >= 5925) return '6 GHz';
  if (mhz >= 4900) return '5 GHz';
  return '2,4 GHz';
}
