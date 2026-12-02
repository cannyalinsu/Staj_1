import 'package:intl/intl.dart';

import '../../domain/models/track_point.dart';
import '../../domain/models/trip.dart';
import '../services/database_service.dart';

abstract class TripRepository {
  /// Yeni, bitmemiş bir gezi açar.
  Future<Trip> start(DateTime at);

  /// Noktayı kaydeder ve gezinin toplam mesafesini günceller.
  Future<void> addPoint(int tripId, TrackPoint point, double totalM);

  /// [steps] verilirse kaydedilir; verilmezse eski değer korunur.
  Future<Trip> finish(
    int tripId, {
    required String title,
    DateTime? endedAt,
    int? steps,
  });

  Future<void> delete(int tripId);

  /// Bitmiş geziler, yeniden eskiye.
  Future<List<Trip>> trips();

  Future<Trip?> byId(int tripId);

  Future<List<TrackPoint>> points(int tripId);

  /// Uygulama kayıt sırasında kapandıysa yarım kalan gezileri kapatır.
  Future<void> closeDangling();

  static String defaultTitle(DateTime at) =>
      'Gezi · ${DateFormat('d MMMM, HH:mm', 'tr').format(at)}';
}

class LocalTripRepository implements TripRepository {
  LocalTripRepository(this._dbService);

  final DatabaseService _dbService;

  /// Bitmiş geziler değişince (kaydet, sil, ad) çağrılır; ana ekran
  /// widget'ını tazelemek için.
  void Function()? onChanged;

  @override
  Future<Trip> start(DateTime at) async {
    final db = await _dbService.db;
    final title = TripRepository.defaultTitle(at);
    final id = await db.insert('trips', {
      'title': title,
      'started_at': at.millisecondsSinceEpoch,
    });
    return Trip(id: id, title: title, startedAt: at);
  }

  @override
  Future<void> addPoint(int tripId, TrackPoint point, double totalM) async {
    final db = await _dbService.db;
    await db.transaction((txn) async {
      await txn.insert('points', point.toRow(tripId));
      await txn.update(
        'trips',
        {'distance_m': totalM},
        where: 'id = ?',
        whereArgs: [tripId],
      );
    });
  }

  @override
  Future<Trip> finish(
    int tripId, {
    required String title,
    DateTime? endedAt,
    int? steps,
  }) async {
    final db = await _dbService.db;
    await db.update(
      'trips',
      {
        'title': title,
        'ended_at': (endedAt ?? DateTime.now()).millisecondsSinceEpoch,
        'steps': ?steps,
      },
      where: 'id = ?',
      whereArgs: [tripId],
    );
    onChanged?.call();
    return (await byId(tripId))!;
  }

  @override
  Future<void> delete(int tripId) async {
    final db = await _dbService.db;
    await db.delete('trips', where: 'id = ?', whereArgs: [tripId]);
    onChanged?.call();
  }

  @override
  Future<List<Trip>> trips() async {
    final db = await _dbService.db;
    final rows = await db.query(
      'trips',
      where: 'ended_at IS NOT NULL',
      orderBy: 'started_at DESC',
    );
    return rows.map(Trip.fromRow).toList();
  }

  @override
  Future<Trip?> byId(int tripId) async {
    final db = await _dbService.db;
    final rows = await db.query('trips', where: 'id = ?', whereArgs: [tripId]);
    return rows.isEmpty ? null : Trip.fromRow(rows.first);
  }

  @override
  Future<List<TrackPoint>> points(int tripId) async {
    final db = await _dbService.db;
    final rows = await db.query(
      'points',
      where: 'trip_id = ?',
      whereArgs: [tripId],
      orderBy: 'time',
    );
    return rows.map(TrackPoint.fromRow).toList();
  }

  @override
  Future<void> closeDangling() async {
    final db = await _dbService.db;
    final open = await db.query('trips', where: 'ended_at IS NULL');
    for (final row in open) {
      final id = row['id'] as int;
      final last = await db.rawQuery(
        'SELECT COUNT(*) AS n, MAX(time) AS t FROM points WHERE trip_id = ?',
        [id],
      );
      final n = last.first['n'] as int;
      if (n < 2) {
        await delete(id);
      } else {
        await db.update(
          'trips',
          {'ended_at': last.first['t']},
          where: 'id = ?',
          whereArgs: [id],
        );
      }
    }
  }
}
