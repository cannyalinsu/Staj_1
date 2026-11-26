import 'dart:convert';
import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart' show listEquals;

/// Çizimde kullanılabilen araçlar.
enum StrokeTool {
  /// Normal kalem.
  pen,

  /// Yarı saydam, kalın fosforlu kalem.
  highlighter,

  /// Altındaki çizgileri silen silgi.
  eraser,
}

/// Çizim sayfasının arka planı.
enum PaperStyle {
  /// Yatay çizgili defter kağıdı.
  lined,

  /// Kareli (matematik) kağıdı.
  grid,

  /// Boş kağıt.
  blank,
}

/// Parmak/kalem ekrana değdiği andan kalkana kadar çizilen tek bir çizgi.
///
/// Koordinatlar sayfa genişliğine göre oranlanmış olarak saklanır
/// (x: 0..1, y: 0..aspectRatio). Böylece çizim hangi ekran boyutunda
/// açılırsa açılsın aynı görünür.
class Stroke {
  const Stroke({
    required this.tool,
    required this.color,
    required this.width,
    required this.points,
  });

  final StrokeTool tool;

  /// ARGB renk değeri (ör. 0xFF000000 siyah).
  final int color;

  /// Çizgi kalınlığı, sayfa genişliğine oranla (ör. 0.006).
  final double width;
  final List<Offset> points;

  Stroke addPoint(Offset point) => Stroke(
    tool: tool,
    color: color,
    width: width,
    points: [...points, point],
  );

  @override
  bool operator ==(Object other) =>
      other is Stroke &&
      other.tool == tool &&
      other.color == color &&
      other.width == width &&
      listEquals(other.points, points);

  @override
  int get hashCode => Object.hash(tool, color, width, Object.hashAll(points));
}

/// Bir nota ait el yazısı / çizim sayfası.
class Drawing {
  const Drawing({
    required this.strokes,
    required this.aspectRatio,
    this.paper = PaperStyle.lined,
  });

  final List<Stroke> strokes;

  /// Sayfanın yüksekliği / genişliği.
  final double aspectRatio;

  final PaperStyle paper;

  /// Hiç görünür çizgi yoksa (sadece silgi izleri olsa bile) boş sayılır.
  bool get isEmpty => strokes.every((s) => s.tool == StrokeTool.eraser);

  /// Görünür çizgilerin kapladığı dikey aralık (oranlı, çizgi kalınlığı dahil).
  /// Önizlemede sayfanın boş kısmı yerine çizimin olduğu yeri göstermek için.
  /// Boş çizimde `null`.
  ({double top, double bottom})? get contentBounds {
    double? top;
    double? bottom;
    for (final s in strokes) {
      if (s.tool == StrokeTool.eraser) continue;
      for (final p in s.points) {
        final t = p.dy - s.width / 2;
        final b = p.dy + s.width / 2;
        if (top == null || t < top) top = t;
        if (bottom == null || b > bottom) bottom = b;
      }
    }
    if (top == null || bottom == null) return null;
    return (
      top: top.clamp(0.0, aspectRatio),
      bottom: bottom.clamp(0.0, aspectRatio),
    );
  }

  // ---- Veritabanında saklamak için JSON dönüşümü ----

  static const _version = 1;

  String toJson() => jsonEncode({
    'v': _version,
    'aspect': _round(aspectRatio),
    'paper': paper.name,
    'strokes': [
      for (final s in strokes)
        {
          't': s.tool.name,
          'c': s.color,
          'w': _round(s.width),
          // [x1, y1, x2, y2, ...] düz liste: daha az yer kaplar.
          'p': [
            for (final p in s.points) ...[_round(p.dx), _round(p.dy)],
          ],
        },
    ],
  });

  factory Drawing.fromJson(String source) {
    final json = jsonDecode(source) as Map<String, dynamic>;
    final strokes = <Stroke>[];
    for (final raw in json['strokes'] as List) {
      final s = raw as Map<String, dynamic>;
      final flat = (s['p'] as List).cast<num>();
      strokes.add(
        Stroke(
          tool: StrokeTool.values.firstWhere(
            (t) => t.name == s['t'],
            orElse: () => StrokeTool.pen,
          ),
          color: s['c'] as int,
          width: (s['w'] as num).toDouble(),
          points: [
            for (var i = 0; i + 1 < flat.length; i += 2)
              Offset(flat[i].toDouble(), flat[i + 1].toDouble()),
          ],
        ),
      );
    }
    return Drawing(
      strokes: strokes,
      aspectRatio: (json['aspect'] as num).toDouble(),
      // Kağıt türü sonradan eklendi; eski kayıtlarda yoksa çizgili sayılır.
      paper: PaperStyle.values.firstWhere(
        (p) => p.name == json['paper'],
        orElse: () => PaperStyle.lined,
      ),
    );
  }

  /// 4 basamak hassasiyet yeterli; JSON'u küçük tutar.
  static double _round(double v) => (v * 10000).roundToDouble() / 10000;

  @override
  bool operator ==(Object other) =>
      other is Drawing &&
      other.aspectRatio == aspectRatio &&
      other.paper == paper &&
      listEquals(other.strokes, strokes);

  @override
  int get hashCode => Object.hash(aspectRatio, paper, Object.hashAll(strokes));
}
