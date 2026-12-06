import 'dart:math';

/// OCR'dan gelen bir yazı satırı: merkez, yükseklik ve eğim (radyan).
class OcrLine {
  const OcrLine(this.text, this.cx, this.cy, this.height, {this.width = 0, this.angle = 0});
  final String text;
  final double cx;
  final double cy;
  final double height;
  final double width;
  final double angle;
}

/// OCR satırlarını fişteki gerçek satırlara birleştirir.
/// Etiket ile tutar ayrı blok gelir ("TOPLAM" ... "*276,00"); fotoğraf eğikse aynı satırdakiler
/// farklı yükseklikte görünür. Önce ortanca eğimle merkezler düzeltilir, sonra dikeyde kümelenir.
String joinRows(List<OcrLine> lines) {
  if (lines.isEmpty) return '';
  // Eğim: uzun satırların açılarının ortancası (kısa parçaların açısı güvenilmez).
  final angles = [for (final l in lines) if (l.width > l.height * 2) l.angle]..sort();
  final a = angles.isEmpty ? 0.0 : angles[angles.length ~/ 2];
  final c = cos(-a), s = sin(-a);
  final items = [
    for (final l in lines) (text: l.text, x: l.cx * c - l.cy * s, y: l.cx * s + l.cy * c, h: l.height),
  ]..sort((p, q) => p.y.compareTo(q.y));

  final rows = <List<({String text, double x, double y, double h})>>[];
  for (final it in items) {
    final row = rows.isEmpty ? null : rows.last;
    if (row != null) {
      final y = row.fold(0.0, (t, r) => t + r.y) / row.length;
      final h = row.fold(0.0, (t, r) => max(t, r.h));
      if ((it.y - y).abs() < h * 0.6) {
        row.add(it);
        continue;
      }
    }
    rows.add([it]);
  }
  return [
    for (final r in rows) (r..sort((p, q) => p.x.compareTo(q.x))).map((x) => x.text).join(' '),
  ].join('\n');
}
