import 'package:drift/drift.dart';

import '../../domain/models/furniture.dart';
import '../database/app_database.dart';

class FurnitureRepository {
  FurnitureRepository(this._db);
  final AppDatabase _db;

  Stream<List<Furniture>> watch(int roomId) {
    final q = _db.select(_db.furnitureItems)
      ..where((f) => f.roomId.equals(roomId))
      ..orderBy([(f) => OrderingTerm.asc(f.id)]);
    return q.watch().map((rows) => rows.map(_toModel).toList());
  }

  Future<int> add(
    int roomId,
    FurnitureKind kind, {
    required double x,
    required double y,
    int quarterTurns = 0,
  }) => _db
      .into(_db.furnitureItems)
      .insert(
        FurnitureItemsCompanion.insert(
          roomId: roomId,
          kind: kind.name,
          name: kind.label,
          width: kind.width,
          depth: kind.depth,
          x: x,
          y: y,
          quarterTurns: Value(quarterTurns),
        ),
      );

  Future<void> save(Furniture f) =>
      (_db.update(_db.furnitureItems)..where((r) => r.id.equals(f.id))).write(
        FurnitureItemsCompanion(
          width: Value(f.width),
          depth: Value(f.depth),
          x: Value(f.x),
          y: Value(f.y),
          quarterTurns: Value(f.quarterTurns),
        ),
      );

  Future<void> delete(int id) =>
      (_db.delete(_db.furnitureItems)..where((r) => r.id.equals(id))).go();

  Furniture _toModel(FurnitureRow r) => Furniture(
    id: r.id,
    roomId: r.roomId,
    kind: FurnitureKind.parse(r.kind),
    name: r.name,
    width: r.width,
    depth: r.depth,
    x: r.x,
    y: r.y,
    quarterTurns: r.quarterTurns,
  );
}
