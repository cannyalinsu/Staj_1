import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:material_ui/material_ui.dart';

import '../../../domain/models/photo.dart';
import '../themes/app_theme.dart';

/// Saha notu iğnesi: mürekkep daire içinde not simgesi.
Marker noteMarker(BuildContext context, LatLng at, VoidCallback onTap) {
  final p = GezginPalette.of(context);
  return Marker(
    point: at,
    width: 34,
    height: 34,
    child: GestureDetector(
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: p.ink,
          shape: BoxShape.circle,
          border: Border.all(color: p.panel, width: 2.5),
        ),
        child: Icon(Icons.edit_note_rounded, size: 18, color: p.paper),
      ),
    ),
  );
}

/// Konum noktası; [heading] varsa baktığı yöne doğru ışık konisi.
class PositionDot extends StatelessWidget {
  const PositionDot({super.key, required this.heading});
  final ValueListenable<double?> heading;

  @override
  Widget build(BuildContext context) {
    final p = GezginPalette.of(context);
    return ValueListenableBuilder<double?>(
      valueListenable: heading,
      builder: (context, deg, _) => Stack(
        alignment: Alignment.center,
        children: [
          if (deg != null)
            Transform.rotate(
              angle: deg * math.pi / 180,
              child: CustomPaint(
                size: const Size(64, 64),
                painter: _Cone(p.trail),
              ),
            ),
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              color: p.trail,
              shape: BoxShape.circle,
              border: Border.all(color: p.panel, width: 3),
            ),
          ),
        ],
      ),
    );
  }
}

class _Cone extends CustomPainter {
  _Cone(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final rect = Rect.fromCircle(center: c, radius: size.width / 2);
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [color.withValues(alpha: 0.6), color.withValues(alpha: 0)],
      ).createShader(rect);
    // Yukarı (kuzey) bakan 60°'lik dilim.
    canvas.drawArc(rect, -math.pi / 2 - math.pi / 6, math.pi / 3, true, paint);
  }

  @override
  bool shouldRepaint(_Cone old) => old.color != color;
}

/// Fotoğraf iğnesi: kağıt çerçeveli küçük resim, altında sivri uç.
/// Grupta birden çok fotoğraf varsa köşede sayı rozeti çıkar.
Marker photoMarker(
  BuildContext context,
  List<Photo> group,
  VoidCallback onTap,
) {
  final p = GezginPalette.of(context);
  final photo = group.last;
  return Marker(
    point: photo.latLng,
    width: 52,
    height: 60,
    alignment: Alignment.topCenter,
    child: GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 52,
            height: 52,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: p.panel,
              borderRadius: BorderRadius.circular(10),
              boxShadow: [
                BoxShadow(
                  color: p.ink.withValues(alpha: 0.3),
                  blurRadius: 4,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(7),
                  child: Image.file(
                    File(photo.path),
                    fit: BoxFit.cover,
                    cacheWidth: 140,
                    errorBuilder: (_, _, _) => Icon(
                      Icons.image_not_supported_outlined,
                      color: p.inkSoft,
                    ),
                  ),
                ),
                if (group.length > 1)
                  Positioned(
                    right: 2,
                    bottom: 2,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: p.ink,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${group.length}',
                        style: TextStyle(
                          color: p.paper,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          CustomPaint(size: const Size(12, 8), painter: _Tip(p.panel)),
        ],
      ),
    ),
  );
}

class _Tip extends CustomPainter {
  _Tip(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_Tip old) => old.color != color;
}

/// OpenStreetMap karo katmanı (anahtarsız, ücretsiz).
TileLayer osmTiles() => TileLayer(
  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
  userAgentPackageName: 'com.murekkep.gezgin',
);

/// Harita köşesindeki zorunlu OSM telif yazısı.
class OsmAttribution extends StatelessWidget {
  const OsmAttribution({super.key});

  @override
  Widget build(BuildContext context) {
    final p = GezginPalette.of(context);
    return SafeArea(
      child: Align(
        alignment: Alignment.bottomLeft,
        child: Container(
          margin: const EdgeInsets.all(6),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          color: p.panel.withValues(alpha: 0.85),
          child: Text(
            '© OpenStreetMap katkıda bulunanlar',
            style: TextStyle(fontSize: 10, color: p.inkSoft),
          ),
        ),
      ),
    );
  }
}

/// Rota çizgisi: koyu kenarlı turuncu iz.
Polyline trailLine(BuildContext context, List<LatLng> points) {
  final p = GezginPalette.of(context);
  return Polyline(
    points: points,
    color: p.trail,
    strokeWidth: 5,
    borderColor: p.ink.withValues(alpha: 0.35),
    borderStrokeWidth: 1.5,
    strokeCap: StrokeCap.round,
    strokeJoin: StrokeJoin.round,
  );
}

/// Rota başı/sonu işareti.
Marker endpointMarker(BuildContext context, LatLng at, {required bool start}) {
  final p = GezginPalette.of(context);
  return Marker(
    point: at,
    width: 18,
    height: 18,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: start ? p.panel : p.ink,
        shape: BoxShape.circle,
        border: Border.all(color: start ? p.ink : p.panel, width: 3),
      ),
    ),
  );
}
