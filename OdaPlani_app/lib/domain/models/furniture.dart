/// Katalogdaki mobilya türleri; ölçüler metre (en × derinlik).
enum FurnitureKind {
  singleBed('Tek kişilik yatak', 0.9, 2.0),
  doubleBed('Çift kişilik yatak', 1.6, 2.0),
  sofa('Kanepe', 2.1, 0.9),
  armchair('Koltuk', 0.85, 0.85),
  diningTable('Yemek masası', 1.6, 0.9),
  chair('Sandalye', 0.45, 0.5),
  desk('Çalışma masası', 1.2, 0.6),
  wardrobe('Gardırop', 1.8, 0.6),
  bookshelf('Kitaplık', 0.8, 0.3),
  tvUnit('TV ünitesi', 1.8, 0.45),
  nightstand('Komodin', 0.45, 0.4),
  fridge('Buzdolabı', 0.7, 0.7),
  washer('Çamaşır makinesi', 0.6, 0.6),
  rug('Halı', 1.6, 2.3, overlaps: true);

  const FurnitureKind(
    this.label,
    this.width,
    this.depth, {
    this.overlaps = false,
  });

  final String label;
  final double width;
  final double depth;

  /// Halı gibi, üstüne başka mobilya konabilen türler.
  final bool overlaps;

  static FurnitureKind parse(String name) => FurnitureKind.values.firstWhere(
    (k) => k.name == name,
    orElse: () => FurnitureKind.chair,
  );
}

/// Odaya yerleştirilmiş mobilya. [x], [y] merkez (m); dönüş 90°'nin katı.
class Furniture {
  const Furniture({
    required this.id,
    required this.roomId,
    required this.kind,
    required this.name,
    required this.width,
    required this.depth,
    required this.x,
    required this.y,
    this.quarterTurns = 0,
  });

  final int id;
  final int roomId;
  final FurnitureKind kind;
  final String name;
  final double width;
  final double depth;
  final double x;
  final double y;
  final int quarterTurns;

  bool get turned => quarterTurns.isOdd;

  /// Plandaki kaplama: dönüşe göre en/derinlik yer değiştirir.
  double get spanX => turned ? depth : width;
  double get spanY => turned ? width : depth;
  double get footprint => width * depth;

  ({double minX, double minY, double maxX, double maxY}) get rect => (
    minX: x - spanX / 2,
    minY: y - spanY / 2,
    maxX: x + spanX / 2,
    maxY: y + spanY / 2,
  );

  Furniture copyWith({
    double? x,
    double? y,
    int? quarterTurns,
    double? width,
    double? depth,
  }) => Furniture(
    id: id,
    roomId: roomId,
    kind: kind,
    name: name,
    width: width ?? this.width,
    depth: depth ?? this.depth,
    x: x ?? this.x,
    y: y ?? this.y,
    quarterTurns: quarterTurns ?? this.quarterTurns,
  );
}
