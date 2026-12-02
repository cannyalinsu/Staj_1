import 'package:latlong2/latlong.dart';

import '../../domain/models/field_note.dart';
import '../services/database_service.dart';

abstract class NoteRepository {
  Future<FieldNote> add(String text, {int? tripId, required LatLng at});

  Future<List<FieldNote>> all();

  Future<List<FieldNote>> ofTrip(int tripId);

  Future<void> delete(int id);

  /// Gezi atılmadan önce notlarını gezisiz iğnelere çevirir.
  Future<void> detach(int tripId);
}

class LocalNoteRepository implements NoteRepository {
  LocalNoteRepository(this._db);

  final DatabaseService _db;

  @override
  Future<FieldNote> add(String text, {int? tripId, required LatLng at}) async {
    final draft = FieldNote(
      id: 0,
      tripId: tripId,
      text: text.trim(),
      lat: at.latitude,
      lng: at.longitude,
      createdAt: DateTime.now(),
    );
    final id = await (await _db.db).insert('notes', draft.toRow());
    return FieldNote.fromRow({...draft.toRow(), 'id': id});
  }

  @override
  Future<List<FieldNote>> all() async {
    final rows = await (await _db.db).query('notes', orderBy: 'created_at');
    return rows.map(FieldNote.fromRow).toList();
  }

  @override
  Future<List<FieldNote>> ofTrip(int tripId) async {
    final rows = await (await _db.db).query(
      'notes',
      where: 'trip_id = ?',
      whereArgs: [tripId],
      orderBy: 'created_at',
    );
    return rows.map(FieldNote.fromRow).toList();
  }

  @override
  Future<void> delete(int id) async {
    await (await _db.db).delete('notes', where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<void> detach(int tripId) async {
    await (await _db.db).update(
      'notes',
      {'trip_id': null},
      where: 'trip_id = ?',
      whereArgs: [tripId],
    );
  }
}
