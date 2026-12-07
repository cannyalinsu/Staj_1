import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:flutter/foundation.dart' show compute;

import 'local_files.dart';

/// Firestore belgesi 1 MB'ı geçemez (Mizan sunucusu 2 MB); görüntüyü küçültüp ~700 KB altına indirir.
/// EXIF (konum, cihaz, çekim zamanı) gönderilmez: yön önce piksellere işlenir, sonra meta veri atılır.
Future<Uint8List?> compressForCloud(String path) => compute(_compress, path);

Uint8List? _compress(String path) {
  final bytes = readFileSync(path);
  var image = img.decodeImage(bytes);
  if (image == null) return null;
  image = img.bakeOrientation(image)..exif = img.ExifData();
  if (image.width > 1400) image = img.copyResize(image, width: 1400);
  for (final q in const [70, 55, 40]) {
    final out = img.encodeJpg(image, quality: q);
    if (out.length < 700 * 1024) return out;
  }
  return img.encodeJpg(img.copyResize(image, width: 900), quality: 40);
}
