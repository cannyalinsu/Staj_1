// Uygulama ikonlarını KopruMark çiziminden üretir:
//   flutter test tool/render_icons_test.dart
// Android eski tip PNG'ler (mipmap-*) ve Windows app_icon.ico yazılır.
// Uyarlanabilir Android ikonu vektördür (mipmap-anydpi-v26), burada değil.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

const _top = Color(0xFF1D242B);
const _bottom = Color(0xFF0A0D10);
const _ring = Color(0xFFF2F4F5);
const _arch = Color(0xFF1E9DF2);

/// [s] boyunda kare ikon: grafit gradyanlı yuvarlak zemin, üstünde işaret.
Future<Uint8List> _render(int s) async {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  final d = s.toDouble();
  final rect = Rect.fromLTWH(0, 0, d, d);
  c.drawRRect(
    RRect.fromRectAndRadius(rect, Radius.circular(d * 0.22)),
    Paint()
      ..shader = ui.Gradient.linear(Offset.zero, Offset(0, d), [_top, _bottom]),
  );
  // İşaret, zeminin %62'si kadar, ortada.
  final m = d * 0.62;
  c.translate((d - m) / 2, (d - m) / 2);
  final stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..isAntiAlias = true;
  c.drawCircle(
    Offset(m / 2, m / 2),
    m * 0.46,
    stroke
      ..color = _ring
      ..strokeWidth = m * 0.07,
  );
  final arch = Path()
    ..moveTo(m * 0.26, m * 0.64)
    ..quadraticBezierTo(m * 0.5, m * 0.22, m * 0.74, m * 0.64)
    ..moveTo(m * 0.2, m * 0.64)
    ..lineTo(m * 0.8, m * 0.64);
  c.drawPath(
    arch,
    stroke
      ..color = _arch
      ..strokeWidth = m * 0.085,
  );
  final img = await rec.endRecording().toImage(s, s);
  final png = await img.toByteData(format: ui.ImageByteFormat.png);
  return png!.buffer.asUint8List();
}

/// PNG gömülü ICO (Vista ve sonrası).
Uint8List _ico(Map<int, Uint8List> pngs) {
  final b = BytesBuilder();
  final head = ByteData(6)
    ..setUint16(2, 1, Endian.little)
    ..setUint16(4, pngs.length, Endian.little);
  b.add(head.buffer.asUint8List());
  var offset = 6 + 16 * pngs.length;
  pngs.forEach((size, data) {
    final e = ByteData(16)
      ..setUint8(0, size >= 256 ? 0 : size)
      ..setUint8(1, size >= 256 ? 0 : size)
      ..setUint16(4, 1, Endian.little)
      ..setUint16(6, 32, Endian.little)
      ..setUint32(8, data.length, Endian.little)
      ..setUint32(12, offset, Endian.little);
    b.add(e.buffer.asUint8List());
    offset += data.length;
  });
  for (final d in pngs.values) {
    b.add(d);
  }
  return b.toBytes();
}

void main() {
  test('ikonları üret', () async {
    await TestWidgetsFlutterBinding.ensureInitialized().runAsync(() async {
      const android = {
        'mdpi': 48,
        'hdpi': 72,
        'xhdpi': 96,
        'xxhdpi': 144,
        'xxxhdpi': 192,
      };
      for (final e in android.entries) {
        File('android/app/src/main/res/mipmap-${e.key}/ic_launcher.png')
            .writeAsBytesSync(await _render(e.value));
      }
      final sizes = [16, 24, 32, 48, 64, 128, 256];
      final pngs = {for (final s in sizes) s: await _render(s)};
      File('windows/runner/resources/app_icon.ico')
          .writeAsBytesSync(_ico(pngs));
    });
  });
}
