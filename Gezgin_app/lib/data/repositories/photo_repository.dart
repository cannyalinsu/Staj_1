import 'package:latlong2/latlong.dart';

import '../../domain/models/photo.dart';
import '../services/database_service.dart';
import '../services/labeling_service.dart';
import '../services/photo_service.dart';

abstract class PhotoRepository {
  /// Kamera ya da galeriden fotoğraf alır; vazgeçilirse null.
  Future<String?> pick({required bool camera});

  /// Fotoğrafı kopyalar, etiketler ve kaydeder. Konum EXIF'te yoksa
  /// [fallback] kullanılır.
  Future<Photo> add(String sourcePath, {int? tripId, required LatLng fallback});

  Future<List<Photo>> all();

  Future<List<Photo>> ofTrip(int tripId);

  Future<void> delete(Photo photo);

  /// Gezi silinmeden önce fotoğraflarını gezisiz iğnelere çevirir.
  Future<void> detach(int tripId);

  /// Silinen gezilerden kalan dosyaları temizler.
  Future<void> cleanOrphans();
}

class LocalPhotoRepository implements PhotoRepository {
  LocalPhotoRepository(this._db, this._files, this._labels);

  final DatabaseService _db;
  final PhotoService _files;
  final LabelingService _labels;

  @override
  Future<String?> pick({required bool camera}) => _files.pick(camera: camera);

  @override
  Future<Photo> add(
    String sourcePath, {
    int? tripId,
    required LatLng fallback,
  }) async {
    final meta = await _files.readMeta(sourcePath);
    final path = await _files.store(sourcePath);
    final labels = await _labels.labelsOf(path);
    final at = meta.at ?? fallback;
    final draft = Photo(
      id: 0,
      tripId: tripId,
      path: path,
      lat: at.latitude,
      lng: at.longitude,
      takenAt: meta.takenAt ?? DateTime.now(),
      labels: labels,
    );
    final id = await (await _db.db).insert('photos', draft.toRow());
    return Photo.fromRow({...draft.toRow(), 'id': id});
  }

  @override
  Future<List<Photo>> all() async {
    final rows = await (await _db.db).query('photos', orderBy: 'taken_at');
    return rows.map(Photo.fromRow).toList();
  }

  @override
  Future<List<Photo>> ofTrip(int tripId) async {
    final rows = await (await _db.db).query(
      'photos',
      where: 'trip_id = ?',
      whereArgs: [tripId],
      orderBy: 'taken_at',
    );
    return rows.map(Photo.fromRow).toList();
  }

  @override
  Future<void> delete(Photo photo) async {
    await (await _db.db).delete(
      'photos',
      where: 'id = ?',
      whereArgs: [photo.id],
    );
    await _files.delete(photo.path);
  }

  @override
  Future<void> detach(int tripId) async {
    await (await _db.db).update(
      'photos',
      {'trip_id': null},
      where: 'trip_id = ?',
      whereArgs: [tripId],
    );
  }

  @override
  Future<void> cleanOrphans() async {
    final rows = await (await _db.db).query('photos', columns: ['path']);
    await _files.cleanOrphans({for (final r in rows) r['path'] as String});
  }
}
