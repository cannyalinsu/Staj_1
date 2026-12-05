import 'dart:math' as math;
import 'dart:typed_data';

import 'models/plan.dart';
import 'signal.dart';

/// Ölçüm noktalarından ters uzaklık ağırlıklı (IDW) tahminle çıkarılan
/// sinyal alanı. Plan [cell] metrelik hücrelere bölünür.
class HeatField {
  HeatField(this.plan, {this.cell = 0.25})
    : cols = math.max(1, (plan.width / cell).ceil()),
      rows = math.max(1, (plan.height / cell).ceil()) {
    values = Float64List(cols * rows);
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        values[r * cols + c] = estimate((c + 0.5) * cell, (r + 0.5) * cell);
      }
    }
  }

  final Plan plan;
  final double cell;
  final int cols;
  final int rows;
  late final Float64List values;

  bool get isEmpty => plan.samples.isEmpty;

  /// Noktadaki tahmini sinyal (dBm). Ölçüm yoksa NaN.
  double estimate(double x, double y) {
    final samples = plan.samples;
    if (samples.isEmpty) return double.nan;
    var sumW = 0.0;
    var sum = 0.0;
    for (final s in samples) {
      final d2 = (s.x - x) * (s.x - x) + (s.y - y) * (s.y - y);
      if (d2 < 0.0025) return s.rssi;
      final w = 1 / d2;
      sumW += w;
      sum += w * s.rssi;
    }
    return sum / sumW;
  }

  double valueAt(double x, double y) {
    final c = (x / cell).floor().clamp(0, cols - 1);
    final r = (y / cell).floor().clamp(0, rows - 1);
    return values[r * cols + c];
  }

  /// Oda içindeki hücreler üzerinde çalışır.
  void _eachRoomCell(void Function(double x, double y, double v) f) {
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final x = (c + 0.5) * cell;
        final y = (r + 0.5) * cell;
        if (plan.roomAt(x, y) != null) f(x, y, values[r * cols + c]);
      }
    }
  }

  /// Oda alanının "iyi çekiyor" eşiğini geçen oranı (0–1).
  double get coverage {
    if (isEmpty) return 0;
    var all = 0;
    var ok = 0;
    _eachRoomCell((x, y, v) {
      all++;
      if (v >= okThreshold) ok++;
    });
    return all == 0 ? 0 : ok / all;
  }

  /// Odanın ortalaması: odada ölçüm varsa ölçümlerden, yoksa tahminden.
  double? roomAverage(Room room) {
    if (isEmpty) return null;
    final own = plan.samplesIn(room);
    if (own.isNotEmpty) {
      return own.map((s) => s.rssi).reduce((a, b) => a + b) / own.length;
    }
    return estimate(room.cx, room.cy);
  }

  bool measured(Room room) => plan.samplesIn(room).isNotEmpty;

  /// En zayıf oda, ortalamasıyla.
  (Room, double)? get weakest {
    (Room, double)? worst;
    for (final room in plan.rooms) {
      final avg = roomAverage(room);
      if (avg == null) continue;
      if (worst == null || avg < worst.$2) worst = (room, avg);
    }
    return worst;
  }

  /// Güçlendirici önerisi. Modemden en zayıf odaya giden doğru üzerinde,
  /// sinyalin hâlâ iyi olduğu en uzak oda noktası seçilir.
  Advice advice() {
    final w = weakest;
    if (w == null) {
      return const Advice('Ölçüm yok', 'Odaları dolaşıp ölç, harita dolsun.');
    }
    final (room, avg) = w;
    if (avg >= okThreshold) {
      return Advice(
        'Güçlendiriciye gerek yok',
        'En zayıf yer ${room.name} bile ${dbm(avg)}. Ev iyi çekiyor.',
      );
    }
    if (!plan.hasRouter) {
      return Advice(
        '${room.name} zayıf çekiyor',
        'Planda modemin yerini işaretle, güçlendirici için yer önereyim.',
      );
    }
    final rx = plan.routerX!, ry = plan.routerY!;
    (double, double)? best;
    for (var t = 0.2; t <= 0.9; t += 0.05) {
      final x = rx + (room.cx - rx) * t;
      final y = ry + (room.cy - ry) * t;
      if (plan.roomAt(x, y) == null) continue;
      if (valueAt(x, y) >= okThreshold + 2) best = (x, y);
    }
    best ??= (rx + (room.cx - rx) * 0.5, ry + (room.cy - ry) * 0.5);
    final host = plan.roomAt(best.$1, best.$2);
    final where = host == null || host == room
        ? 'modemle ${room.name} arasına'
        : '${host.name} içinde, ${room.name} tarafına';
    return Advice(
      'Güçlendiriciyi $where koy',
      '${room.name} ortalama ${dbm(avg)}. İşaretli nokta sinyali hâlâ iyi '
          'alıyor ve zayıf odaya yakın.',
      x: best.$1,
      y: best.$2,
    );
  }
}

class Advice {
  const Advice(this.title, this.body, {this.x, this.y});
  final String title;
  final String body;
  final double? x;
  final double? y;
  bool get hasSpot => x != null && y != null;
}
