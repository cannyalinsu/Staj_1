/// Türkçe tutar biçimleri: `1.234,56`, `*1.234,56`, `₺1.234,56`, karekodda `1234.56`.
double? parseAmount(String raw) {
  var s = raw
      .replaceAll(RegExp(r'[*₺\s]'), '')
      .replaceAll(RegExp(r'TL$', caseSensitive: false), '')
      // OCR'ın rakam yerine okuduğu harfler.
      .replaceAll(RegExp('[Oo]'), '0')
      .replaceAll(RegExp('[Il|]'), '1');
  if (s.isEmpty) return null;
  if (s.contains(',')) {
    s = s.replaceAll('.', '').replaceAll(',', '.');
  } else if (!RegExp(r'^\d+\.\d{1,2}$').hasMatch(s)) {
    s = s.replaceAll('.', '');
  }
  return double.tryParse(s);
}

/// Kuruşa yuvarlar.
double r2(double v) => (v * 100).roundToDouble() / 100;

/// `₺1.234,56`
String tl(double v, {bool symbol = true}) {
  final neg = v < 0;
  final cents = (v.abs() * 100).round();
  final whole = (cents ~/ 100).toString();
  final buf = StringBuffer();
  for (var i = 0; i < whole.length; i++) {
    if (i > 0 && (whole.length - i) % 3 == 0) buf.write('.');
    buf.write(whole[i]);
  }
  final s = '$buf,${(cents % 100).toString().padLeft(2, '0')}';
  return '${neg ? '-' : ''}${symbol ? '₺' : ''}$s';
}

/// İki tutar kuruş toleransıyla eşit mi.
bool near(double a, double b, {double tol = 0.05}) => (a - b).abs() <= tol;
