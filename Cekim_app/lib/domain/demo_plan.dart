import 'models/plan.dart';

/// Sunum ve emülatör için örnek ev: 3+1, modem salonda, yatak odası zayıf.
Plan demoPlan() {
  final now = DateTime.now();
  Sample s(double x, double y, double rssi) =>
      Sample(x: x, y: y, rssi: rssi, frequency: 5180, linkSpeed: 0, createdAt: now);
  return Plan(
    id: 0,
    name: 'Örnek ev',
    width: 12,
    height: 10,
    routerX: 2.5,
    routerY: 7.5,
    rooms: const [
      Room(name: 'Salon', x: 0.5, y: 5, w: 6, h: 4.5),
      Room(name: 'Mutfak', x: 0.5, y: 0.5, w: 4, h: 4.5),
      Room(name: 'Koridor', x: 4.5, y: 3.5, w: 3.5, h: 1.5),
      Room(name: 'Banyo', x: 4.5, y: 0.5, w: 3, h: 3),
      Room(name: 'Çocuk odası', x: 6.5, y: 5, w: 5, h: 4.5),
      Room(name: 'Yatak odası', x: 8, y: 0.5, w: 3.5, h: 4.5),
    ],
    samples: [
      s(2.5, 7, -41), s(5, 8.5, -49), s(1.5, 5.8, -50),
      s(2, 2.5, -58), s(3.8, 1.2, -63),
      s(6.2, 4.2, -64), s(5.8, 1.8, -71),
      s(8, 6.5, -68), s(10.5, 8.5, -74),
      s(9.2, 3.8, -77), s(10.6, 1.4, -84),
    ],
  );
}
