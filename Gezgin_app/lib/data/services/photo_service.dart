import 'dart:io';

import 'package:exif/exif.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Fotoğraf seçme, uygulama klasörüne kopyalama ve EXIF okuma.
class PhotoService {
  final _picker = ImagePicker();

  /// Sistem kamerası ya da galeri; vazgeçilirse null.
  Future<String?> pick({required bool camera}) async {
    final file = await _picker.pickImage(
      source: camera ? ImageSource.camera : ImageSource.gallery,
      maxWidth: 2048,
      maxHeight: 2048,
      imageQuality: 85,
    );
    return file?.path;
  }

  Future<Directory> _dir() async {
    final dir = Directory(
      p.join((await getApplicationDocumentsDirectory()).path, 'photos'),
    );
    if (!dir.existsSync()) await dir.create(recursive: true);
    return dir;
  }

  /// Seçilen dosyayı kalıcı klasöre kopyalar, yeni yolu döner.
  Future<String> store(String sourcePath) async {
    final dir = await _dir();
    final ext = p.extension(sourcePath).isEmpty
        ? '.jpg'
        : p.extension(sourcePath);
    final target = p.join(
      dir.path,
      '${DateTime.now().microsecondsSinceEpoch}$ext',
    );
    await File(sourcePath).copy(target);
    return target;
  }

  Future<void> delete(String path) async {
    final f = File(path);
    if (f.existsSync()) await f.delete();
  }

  /// Veritabanında kaydı olmayan artık dosyaları siler.
  Future<void> cleanOrphans(Set<String> known) async {
    final dir = await _dir();
    await for (final f in dir.list()) {
      if (f is File && !known.contains(f.path)) await f.delete();
    }
  }

  /// Fotoğrafın içindeki GPS konumu ve çekim zamanı (varsa).
  Future<({LatLng? at, DateTime? takenAt})> readMeta(String path) async {
    try {
      final tags = await readExifFromBytes(await File(path).readAsBytes());
      return (at: _gps(tags), takenAt: _date(tags));
    } catch (_) {
      return (at: null, takenAt: null);
    }
  }

  static LatLng? _gps(Map<String, IfdTag> t) {
    double? coord(String key, String refKey, String negative) {
      final values = t[key]?.values.toList();
      if (values == null || values.length < 3) return null;
      double r(Object v) => v is Ratio ? v.numerator / v.denominator : 0;
      final deg = r(values[0]) + r(values[1]) / 60 + r(values[2]) / 3600;
      return t[refKey]?.printable.trim() == negative ? -deg : deg;
    }

    final lat = coord('GPS GPSLatitude', 'GPS GPSLatitudeRef', 'S');
    final lng = coord('GPS GPSLongitude', 'GPS GPSLongitudeRef', 'W');
    if (lat == null || lng == null || (lat == 0 && lng == 0)) return null;
    return LatLng(lat, lng);
  }

  static DateTime? _date(Map<String, IfdTag> t) {
    // "2026:12:02 10:15:30"
    final raw = t['EXIF DateTimeOriginal']?.printable.trim();
    if (raw == null || raw.length < 19) return null;
    return DateTime.tryParse(
      '${raw.substring(0, 10).replaceAll(':', '-')}T${raw.substring(11, 19)}',
    );
  }
}
