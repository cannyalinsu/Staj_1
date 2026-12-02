import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../domain/geometry.dart';
import '../../../domain/models/furniture.dart';
import '../../../domain/scene3d.dart';
import '../themes/app_theme.dart';
import 'furniture_painter.dart';

/// Kameraya bakan duvarı kesilmiş (maket gibi) 3B oda: zemin, duvarlar ve
/// kutu biçiminde mobilyalar. Ressam algoritmasıyla uzaktan yakına çizer.
class Room3dPainter extends CustomPainter {
  Room3dPainter({
    required this.room,
    required this.ceiling,
    required this.items,
    required this.camera,
    required this.palette,
    this.selected,
    this.invalid = const {},
  });

  final List<Vec2> room;
  final double ceiling;
  final List<Furniture> items;
  final OrbitCamera camera;
  final OdaPalette palette;
  final int? selected;
  final Set<int> invalid;

  static const _cutHeight = 0.12;
  static final _light = const Vec3(0.45, 1, 0.65).normalized;

  @override
  void paint(Canvas canvas, Size size) {
    if (room.length < 3) return;
    final p = palette;
    canvas.clipRect(Offset.zero & size);

    Path? path(List<Vec3> pts) {
      final v = OrbitCamera.clipNear([for (final q in pts) camera.toView(q)]);
      if (v.length < 3) return null;
      final out = Path()
        ..addPolygon([for (final q in v) camera.viewToScreen(q, size)], true);
      return out;
    }

    Color shade(Color base, Vec3 normal) {
      final diffuse = math.max(0.0, normal.dot(_light));
      return Color.lerp(p.ink, base, 0.78 + 0.22 * diffuse)!;
    }

    // Zemin ve 50 cm ızgara.
    final floor = path([for (final v in room) Vec3.fromPlan(v)]);
    if (floor != null) {
      canvas.drawPath(floor, Paint()..color = p.card);
      canvas.save();
      canvas.clipPath(floor);
      final b = bounds(room);
      final grid = Paint()
        ..color = p.grid
        ..strokeWidth = 1;
      for (var x = (b.minX * 2).floorToDouble() / 2; x <= b.maxX; x += 0.5) {
        _line(canvas, size, Vec3(x, 0, b.minY), Vec3(x, 0, b.maxY), grid);
      }
      for (var y = (b.minY * 2).floorToDouble() / 2; y <= b.maxY; y += 0.5) {
        _line(canvas, size, Vec3(b.minX, 0, y), Vec3(b.maxX, 0, y), grid);
      }
      canvas.restore();
    }

    // Mobilya gölgeleri (zemine düşen taban).
    for (final f in items.where((f) => !f.kind.overlaps)) {
      final s = path([for (final c in f.corners) Vec3.fromPlan(c, 0.001)]);
      if (s != null) {
        canvas.drawPath(s, Paint()..color = p.ink.withValues(alpha: 0.1));
      }
    }

    // Duvarlar: kameranın dışında kaldığı (önde duran) duvarlar alçaltılır.
    final eye = camera.eye;
    final signed = _signedArea(room);
    final far = <_Face>[], near = <_Face>[];
    for (var i = 0; i < room.length; i++) {
      final a = room[i], b = room[(i + 1) % room.length];
      final ex = b.x - a.x, ey = b.y - a.y;
      final len = math.sqrt(ex * ex + ey * ey);
      if (len == 0) continue;
      final n = signed > 0
          ? Vec3(ey / len, 0, -ex / len)
          : Vec3(-ey / len, 0, ex / len);
      final outside = (eye - Vec3.fromPlan(a)).dot(n) > 0;
      final h = outside ? _cutHeight : ceiling;
      final quad = [
        Vec3.fromPlan(a),
        Vec3.fromPlan(b),
        Vec3.fromPlan(b, h),
        Vec3.fromPlan(a, h),
      ];
      // İç yüz odaya bakar; ışıklandırma için ters normal.
      final face = _Face(quad, shade(p.paper, n * -1), stroke: p.inkSoft);
      (outside ? near : far).add(face);
    }

    // Mobilya yüzleri (görünmeyen arka yüzler atılır).
    final boxes = <_Face>[];
    for (final f in items) {
      final sel = f.id == selected, bad = invalid.contains(f.id);
      final base = f.kind.overlaps
          ? Color.lerp(p.card, p.tape, 0.45)!
          : bad
          ? Color.lerp(p.card, p.dimension, 0.55)!
          : sel
          ? Color.lerp(p.card, p.tape, 0.7)!
          : Color.lerp(p.card, p.inkSoft, 0.1)!;
      final stroke = bad ? p.dimension : (sel ? p.ink : p.inkSoft);
      final alpha = f.detected && !sel ? 0.72 : 1.0;
      final bottom = [for (final c in f.corners) Vec3.fromPlan(c)];
      final top = [for (final c in f.corners) Vec3.fromPlan(c, f.height)];
      final center = Vec3(f.x, f.height / 2, f.y);

      void add(List<Vec3> quad, Vec3 normal, {Furniture? icon}) {
        final mid = quad.reduce((a, b) => a + b) * (1 / quad.length);
        if ((eye - mid).dot(normal) <= 0) return;
        boxes.add(
          _Face(
            quad,
            shade(base, normal).withValues(alpha: alpha),
            stroke: stroke,
            strokeWidth: sel ? 2 : 1,
            icon: icon,
          ),
        );
      }

      add(top, Vec3.up, icon: f);
      for (var i = 0; i < 4; i++) {
        final j = (i + 1) % 4;
        final mid = (bottom[i] + bottom[j]) * 0.5;
        final n = Vec3(mid.x - center.x, 0, mid.z - center.z).normalized;
        add([bottom[i], bottom[j], top[j], top[i]], n);
      }
    }

    double depth(_Face f) =>
        camera.toView(f.pts.reduce((a, b) => a + b) * (1 / f.pts.length)).z;
    for (final group in [far, boxes, near]) {
      group.sort((a, b) => depth(b).compareTo(depth(a)));
      for (final f in group) {
        final pth = path(f.pts);
        if (pth == null) continue;
        canvas.drawPath(pth, Paint()..color = f.fill);
        canvas.drawPath(
          pth,
          Paint()
            ..color = f.stroke
            ..style = PaintingStyle.stroke
            ..strokeWidth = f.strokeWidth
            ..strokeJoin = StrokeJoin.round,
        );
        final icon = f.icon;
        if (icon != null) _paintIcon(canvas, size, icon, f.pts);
      }
    }
  }

  void _paintIcon(Canvas canvas, Size size, Furniture f, List<Vec3> top) {
    final pts = [for (final q in top) camera.project(q, size)];
    if (pts.any((o) => o == null)) return;
    final o = pts.cast<Offset>();
    final w = math.min((o[0] - o[2]).distance, (o[1] - o[3]).distance);
    final iconSize = (w * 0.32).clamp(0.0, 30.0);
    if (iconSize < 11) return;
    final center = o.reduce((a, b) => a + b) / 4;
    final icon = furnitureIcon(f.kind);
    final bad = invalid.contains(f.id);
    final tp = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          fontSize: iconSize,
          color: bad ? palette.dimension : palette.ink.withValues(alpha: 0.65),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  void _line(Canvas canvas, Size size, Vec3 a, Vec3 b, Paint paint) {
    var va = camera.toView(a), vb = camera.toView(b);
    const n = OrbitCamera.near;
    if (va.z < n && vb.z < n) return;
    if (va.z < n) va = va + (vb - va) * ((n - va.z) / (vb.z - va.z));
    if (vb.z < n) vb = vb + (va - vb) * ((n - vb.z) / (va.z - vb.z));
    canvas.drawLine(
      camera.viewToScreen(va, size),
      camera.viewToScreen(vb, size),
      paint,
    );
  }

  static double _signedArea(List<Vec2> pts) {
    var s = 0.0;
    for (var i = 0; i < pts.length; i++) {
      final a = pts[i], b = pts[(i + 1) % pts.length];
      s += a.x * b.y - b.x * a.y;
    }
    return s / 2;
  }

  @override
  bool shouldRepaint(Room3dPainter old) =>
      old.camera != camera ||
      old.items != items ||
      old.room != room ||
      old.selected != selected ||
      old.palette != palette ||
      old.ceiling != ceiling;
}

class _Face {
  _Face(
    this.pts,
    this.fill, {
    required this.stroke,
    this.strokeWidth = 1,
    this.icon,
  });

  final List<Vec3> pts;
  final Color fill;
  final Color stroke;
  final double strokeWidth;
  final Furniture? icon;
}
