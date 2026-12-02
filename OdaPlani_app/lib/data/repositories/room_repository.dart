import 'package:drift/drift.dart';

import '../../domain/geometry.dart';
import '../../domain/models/room.dart';
import '../database/app_database.dart';

class RoomRepository {
  RoomRepository(this._db);
  final AppDatabase _db;

  Stream<List<Room>> watchAll() {
    final q = _db.select(_db.rooms)
      ..orderBy([(r) => OrderingTerm.desc(r.updatedAt)]);
    return q.watch().map((rows) => rows.map(_toRoom).toList());
  }

  Stream<Room?> watch(int id) {
    final q = _db.select(_db.rooms)..where((r) => r.id.equals(id));
    return q.watchSingleOrNull().map((r) => r == null ? null : _toRoom(r));
  }

  Future<int> create(String name, {double ceilingHeight = 2.7}) => _db
      .into(_db.rooms)
      .insert(
        RoomsCompanion.insert(
          name: name.trim(),
          ceilingHeight: Value(ceilingHeight),
        ),
      );

  Future<void> update(
    int id, {
    String? name,
    double? ceilingHeight,
    List<Vec2>? polygon,
  }) {
    return (_db.update(_db.rooms)..where((r) => r.id.equals(id))).write(
      RoomsCompanion(
        name: name == null ? const Value.absent() : Value(name.trim()),
        ceilingHeight: Value.absentIfNull(ceilingHeight),
        polygon: polygon == null
            ? const Value.absent()
            : Value(Room.encodePolygon(polygon)),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> delete(int id) =>
      (_db.delete(_db.rooms)..where((r) => r.id.equals(id))).go();

  Room _toRoom(RoomRow r) => Room(
    id: r.id,
    name: r.name,
    ceilingHeight: r.ceilingHeight,
    polygon: Room.decodePolygon(r.polygon),
    createdAt: r.createdAt,
    updatedAt: r.updatedAt,
  );
}
