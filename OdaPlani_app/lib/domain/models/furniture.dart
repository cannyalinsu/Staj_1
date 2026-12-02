import 'dart:math' as math;

import '../geometry.dart';

/// Katalogdaki mobilya türleri; ölçüler metre (en × derinlik × yükseklik).
enum FurnitureKind {
  singleBed('Tek kişilik yatak', 0.9, 2.0, 0.5),
  doubleBed('Çift kişilik yatak', 1.6, 2.0, 0.5),
  sofa('Kanepe', 2.1, 0.9, 0.85),
  armchair('Koltuk', 0.85, 0.85, 0.85),
  diningTable('Yemek masası', 1.6, 0.9, 0.75),
  chair('Sandalye', 0.45, 0.5, 0.9),
  desk('Çalışma masası', 1.2, 0.6, 0.75),
  wardrobe('Gardırop', 1.8, 0.6, 2.0),
  bookshelf('Kitaplık', 0.8, 0.3, 1.8),
  tvUnit('TV ünitesi', 1.8, 0.45, 0.5),
  nightstand('Komodin', 0.45, 0.4, 0.55),
  fridge('Buzdolabı', 0.7, 0.7, 1.8),
  washer('Çamaşır makinesi', 0.6, 0.6, 0.85),
  plant('Saksı bitkisi', 0.4, 0.4, 1.0),
  generic('Eşya', 0.5, 0.5, 0.5),
  rug('Halı', 1.6, 2.3, 0.02, overlaps: true);

  const FurnitureKind(
    this.label,
    this.width,
    this.depth,
    this.height, {
    this.overlaps = false,
  });

  final String label;
  final double width;
  final double depth;
  final double height;

  /// Halı gibi, üstüne başka mobilya konabilen türler.
  final bool overlaps;

  static FurnitureKind parse(String name) => FurnitureKind.values.firstWhere(
    (k) => k.name == name,
    orElse: () => FurnitureKind.generic,
  );
}

/// Odaya yerleştirilmiş mobilya. [x], [y] zemindeki merkez (m);
/// [angle] dikey eksen etrafında dönüş (radyan).
class Furniture {
  const Furniture({
    required this.id,
    required this.roomId,
    required this.kind,
    required this.name,
    required this.width,
    required this.depth,
    required this.height,
    required this.x,
    required this.y,
    this.angle = 0,
    this.detected = false,
  });

  final int id;
  final int roomId;
  final FurnitureKind kind;
  final String name;
  final double width;
  final double depth;
  final double height;
  final double x;
  final double y;
  final double angle;

  /// Taramada kameradan tahmin edildi (kullanıcı henüz düzeltmedi).
  final bool detected;

  double get footprint => width * depth;

  /// Zemindeki dört köşe (saat yönünün tersine, plan koordinatı).
  List<Vec2> get corners => orientedRect(x, y, width, depth, angle);

  Furniture copyWith({
    FurnitureKind? kind,
    String? name,
    double? x,
    double? y,
    double? angle,
    double? width,
    double? depth,
    double? height,
    bool? detected,
  }) => Furniture(
    id: id,
    roomId: roomId,
    kind: kind ?? this.kind,
    name: name ?? this.name,
    width: width ?? this.width,
    depth: depth ?? this.depth,
    height: height ?? this.height,
    x: x ?? this.x,
    y: y ?? this.y,
    angle: angle ?? this.angle,
    detected: detected ?? this.detected,
  );
}

/// Merkezi ([cx], [cy]), boyutu [w] × [d], [angle] kadar dönmüş dikdörtgen.
List<Vec2> orientedRect(
  double cx,
  double cy,
  double w,
  double d,
  double angle,
) {
  final c = math.cos(angle), s = math.sin(angle);
  Vec2 at(double lx, double ly) =>
      Vec2(cx + lx * c - ly * s, cy + lx * s + ly * c);
  return [
    at(-w / 2, -d / 2),
    at(w / 2, -d / 2),
    at(w / 2, d / 2),
    at(-w / 2, d / 2),
  ];
}

/// Açıyı [step] katına yuvarlar ve 0–2π aralığına getirir.
double snapAngle(double a, {double step = math.pi / 12}) {
  final r = (a / step).round() * step;
  final full = 2 * math.pi;
  return ((r % full) + full) % full;
}
