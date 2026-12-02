import 'dart:convert';

import '../geometry.dart';

/// Ölçülen bir oda. [polygon] köşeleri metre cinsinden, saat yönü fark etmez.
class Room {
  const Room({
    required this.id,
    required this.name,
    required this.ceilingHeight,
    required this.polygon,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final String name;
  final double ceilingHeight;
  final List<Vec2> polygon;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isMeasured => polygon.length >= 3;
  double get area => polygonArea(polygon);
  double get perimeter => polygonPerimeter(polygon);

  /// Duvar alanı (kapı/pencere düşülmeden): çevre × tavan yüksekliği.
  double get wallArea => perimeter * ceilingHeight;

  static List<Vec2> decodePolygon(String? json) {
    if (json == null || json.isEmpty) return const [];
    final list = jsonDecode(json) as List;
    return [
      for (final p in list)
        Vec2((p[0] as num).toDouble(), (p[1] as num).toDouble()),
    ];
  }

  static String encodePolygon(List<Vec2> polygon) => jsonEncode([
    for (final p in polygon) [p.x, p.y],
  ]);
}
