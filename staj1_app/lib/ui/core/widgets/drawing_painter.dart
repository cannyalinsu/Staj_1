import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../domain/models/drawing.dart';

/// Kağıt rengi. Çizim her zaman açık renk kağıt üzerinde durur ki
/// siyah mürekkep koyu temada da görünsün.
const paperColor = Color(0xFFFFFDF7);
const _ruleColor = Color(0xFFDCE6F0);

/// Satır çizgileri arası mesafe, sayfa genişliğine oranla.
const _ruleSpacing = 0.06;

/// Çizgili kağıt arka planını çizer.
class PaperPainter extends CustomPainter {
  const PaperPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = paperColor);
    final spacing = size.width * _ruleSpacing;
    final paint = Paint()
      ..color = _ruleColor
      ..strokeWidth = 1;
    for (var y = spacing * 2; y < size.height; y += spacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(PaperPainter oldDelegate) => false;
}

/// Kalem darbelerini çizer.
///
/// Bitmiş darbeler [cache] ile bir kez resme (Picture) dönüştürülür; her
/// karede sadece o resim ve o an çizilen [activeStroke] çizilir. Böylece
/// sayfada yüzlerce çizgi olsa da çizim akıcı kalır.
class StrokesPainter extends CustomPainter {
  StrokesPainter({
    required this.strokes,
    this.activeStroke,
    this.cache,
    super.repaint,
  });

  final List<Stroke> strokes;
  final Stroke? activeStroke;
  final StrokesPictureCache? cache;

  @override
  void paint(Canvas canvas, Size size) {
    // Silgi (BlendMode.clear) sadece bu katmandaki çizgileri silsin,
    // alttaki kağıdı değil.
    canvas.saveLayer(Offset.zero & size, Paint());
    final cache = this.cache;
    if (cache != null) {
      canvas.drawPicture(cache.pictureFor(strokes, size));
    } else {
      for (final s in strokes) {
        paintStroke(canvas, s, size.width);
      }
    }
    final active = activeStroke;
    if (active != null) paintStroke(canvas, active, size.width);
    canvas.restore();
  }

  @override
  bool shouldRepaint(StrokesPainter oldDelegate) =>
      !identical(oldDelegate.strokes, strokes) ||
      oldDelegate.activeStroke != activeStroke;
}

/// Tek bir darbeyi çizer. Koordinatlar oranlı saklandığı için [scale]
/// (sayfanın piksel genişliği) ile çarpılır.
void paintStroke(Canvas canvas, Stroke stroke, double scale) {
  if (stroke.points.isEmpty) return;

  final paint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = stroke.width * scale
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..isAntiAlias = true;

  switch (stroke.tool) {
    case StrokeTool.pen:
      paint.color = Color(stroke.color);
    case StrokeTool.highlighter:
      paint
        ..color = Color(stroke.color).withValues(alpha: 0.4)
        ..strokeCap = StrokeCap.square;
    case StrokeTool.eraser:
      paint.blendMode = BlendMode.clear;
  }

  final points = [for (final p in stroke.points) p * scale];

  // Tek dokunuş: nokta çiz.
  if (points.length == 1) {
    canvas.drawCircle(
      points.first,
      paint.strokeWidth / 2,
      paint..style = PaintingStyle.fill,
    );
    return;
  }

  // Noktaları düz çizgilerle değil, aralarındaki orta noktalardan geçen
  // eğrilerle birleştiriyoruz; el yazısı daha yumuşak görünür.
  final path = Path()..moveTo(points.first.dx, points.first.dy);
  for (var i = 1; i < points.length - 1; i++) {
    final mid = (points[i] + points[i + 1]) / 2;
    path.quadraticBezierTo(points[i].dx, points[i].dy, mid.dx, mid.dy);
  }
  path.lineTo(points.last.dx, points.last.dy);
  canvas.drawPath(path, paint);
}

/// Bitmiş darbelerin resmini saklar; darbeler ya da boyut değişince yeniler.
class StrokesPictureCache {
  List<Stroke>? _strokes;
  Size? _size;
  ui.Picture? _picture;

  ui.Picture pictureFor(List<Stroke> strokes, Size size) {
    final cached = _picture;
    if (cached != null && identical(strokes, _strokes) && size == _size) {
      return cached;
    }
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    for (final s in strokes) {
      paintStroke(canvas, s, size.width);
    }
    cached?.dispose();
    _strokes = strokes;
    _size = size;
    return _picture = recorder.endRecording();
  }

  void dispose() {
    _picture?.dispose();
    _picture = null;
  }
}
