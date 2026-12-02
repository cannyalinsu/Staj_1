import 'package:intl/intl.dart';

/// Ekranda gösterilen sayıların ortak biçimleri (Türkçe).
abstract final class Fmt {
  static final _km = NumberFormat('0.00', 'tr');
  static final _speed = NumberFormat('0.0', 'tr');
  static final _count = NumberFormat.decimalPattern('tr');

  /// 850 m · 2,41 km
  static String distance(double m) =>
      m < 1000 ? '${m.round()} m' : '${_km.format(m / 1000)} km';

  /// 04:07 · 1:04:07
  static String clock(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final h = d.inHours, m = d.inMinutes % 60, s = d.inSeconds % 60;
    return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
  }

  /// 42 dk · 1 sa 05 dk
  static String duration(Duration d) {
    final h = d.inHours, m = d.inMinutes % 60;
    if (h == 0) return '${d.inMinutes < 1 ? '<1' : m} dk';
    return '$h sa ${m.toString().padLeft(2, '0')} dk';
  }

  /// 12.408
  static String count(int n) => _count.format(n);

  static String speed(double kmh) => '${_speed.format(kmh)} km/sa';

  static String date(DateTime d) =>
      DateFormat('d MMMM y, EEEE', 'tr').format(d);
}
