import 'dart:math' as math;

/// İvmeölçer (yerçekimi dahil) ve manyetometre okumalarından pusula yönü.
///
/// Android `SensorManager.getRotationMatrix` + `getOrientation` ile aynı
/// hesap: doğu = manyetik × yerçekimi, kuzey = yerçekimi × doğu,
/// yön = atan2(doğu.y, kuzey.y). Telefon dik ya da yatık tutulsa da çalışır.
///
/// Dönüş: 0 = kuzey, 90 = doğu (derece, 0–360). Veri geçersizse null.
double? headingFrom({
  required double ax,
  required double ay,
  required double az,
  required double mx,
  required double my,
  required double mz,
}) {
  var hx = my * az - mz * ay;
  var hy = mz * ax - mx * az;
  var hz = mx * ay - my * ax;
  final normH = math.sqrt(hx * hx + hy * hy + hz * hz);
  if (normH < 0.1) return null; // serbest düşüş ya da manyetik alan yok
  hx /= normH;
  hy /= normH;
  hz /= normH;
  final normA = math.sqrt(ax * ax + ay * ay + az * az);
  final nx = ax / normA, nz = az / normA;
  // kuzey.y = gz*hx - gx*hz
  final northY = nz * hx - nx * hz;
  final deg = math.atan2(hy, northY) * 180 / math.pi;
  return (deg + 360) % 360;
}

/// Açıları yumuşatır (359° → 1° geçişinde zıplamadan).
double smoothAngle(double previous, double next, {double factor = 0.15}) {
  final diff = ((next - previous + 540) % 360) - 180;
  return (previous + diff * factor + 360) % 360;
}

/// 8 yön: K, KD, D, GD, G, GB, B, KB.
String compassLabel(double deg) {
  const names = ['K', 'KD', 'D', 'GD', 'G', 'GB', 'B', 'KB'];
  return names[((deg + 22.5) % 360 ~/ 45)];
}
