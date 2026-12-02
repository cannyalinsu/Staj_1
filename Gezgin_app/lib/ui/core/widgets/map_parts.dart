import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../themes/app_theme.dart';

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
