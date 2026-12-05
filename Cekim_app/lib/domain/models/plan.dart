/// Ev planı: metre cinsinden alan, odalar, modem ve ölçüm noktaları.
class Plan {
  const Plan({
    required this.id,
    required this.name,
    required this.width,
    required this.height,
    this.routerX,
    this.routerY,
    this.rooms = const [],
    this.samples = const [],
  });

  final int id;
  final String name;
  final double width;
  final double height;
  final double? routerX;
  final double? routerY;
  final List<Room> rooms;
  final List<Sample> samples;

  bool get hasRouter => routerX != null && routerY != null;

  Plan copyWith({
    String? name,
    double? width,
    double? height,
    double? Function()? routerX,
    double? Function()? routerY,
    List<Room>? rooms,
    List<Sample>? samples,
  }) => Plan(
    id: id,
    name: name ?? this.name,
    width: width ?? this.width,
    height: height ?? this.height,
    routerX: routerX != null ? routerX() : this.routerX,
    routerY: routerY != null ? routerY() : this.routerY,
    rooms: rooms ?? this.rooms,
    samples: samples ?? this.samples,
  );

  /// Noktayı içeren ilk oda (üst üste binenlerde sonradan çizilen önde).
  Room? roomAt(double x, double y) {
    for (final r in rooms.reversed) {
      if (r.contains(x, y)) return r;
    }
    return null;
  }

  List<Sample> samplesIn(Room room) =>
      [for (final s in samples) if (room.contains(s.x, s.y)) s];
}

class Room {
  const Room({
    this.id,
    required this.name,
    required this.x,
    required this.y,
    required this.w,
    required this.h,
  });

  final int? id;
  final String name;
  final double x;
  final double y;
  final double w;
  final double h;

  double get cx => x + w / 2;
  double get cy => y + h / 2;

  bool contains(double px, double py) =>
      px >= x && px <= x + w && py >= y && py <= y + h;

  Room copyWith({String? name}) =>
      Room(id: id, name: name ?? this.name, x: x, y: y, w: w, h: h);
}

class Sample {
  const Sample({
    this.id,
    required this.x,
    required this.y,
    required this.rssi,
    this.linkSpeed,
    this.frequency,
    required this.createdAt,
  });

  final int? id;
  final double x;
  final double y;

  /// Sinyal gücü, dBm (ör. -52).
  final double rssi;
  final int? linkSpeed;
  final int? frequency;
  final DateTime createdAt;
}
