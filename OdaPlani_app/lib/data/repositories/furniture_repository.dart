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
    double angle = 0,
    double? width,
    double? depth,
    double? height,
    bool detected = false,
  }) => _db
      .into(_db.furnitureItems)
      .insert(
        FurnitureItemsCompanion.insert(
          roomId: roomId,
          kind: kind.name,
          name: kind.label,
          width: width ?? kind.width,
          depth: depth ?? kind.depth,
          height: Value(height ?? kind.height),
          x: x,
          y: y,
          angle: Value(angle),
          detected: Value(detected),
        ),
      );

  Future<void> save(Furniture f) =>
      (_db.update(_db.furnitureItems)..where((r) => r.id.equals(f.id))).write(
        FurnitureItemsCompanion(
          kind: Value(f.kind.name),
          name: Value(f.name),
          width: Value(f.width),
          depth: Value(f.depth),
          height: Value(f.height),
          x: Value(f.x),
          y: Value(f.y),
          angle: Value(f.angle),
          detected: Value(f.detected),
        ),
      );

  /// Kullanıcının düzeltmediği tarama tahminlerini siler.
  Future<void> deleteDetected(int roomId) => (_db.delete(
    _db.furnitureItems,
  )..where((r) => r.roomId.equals(roomId) & r.detected.equals(true))).go();

  Future<void> delete(int id) =>
      (_db.delete(_db.furnitureItems)..where((r) => r.id.equals(id))).go();

  Furniture _toModel(FurnitureRow r) {
    final kind = FurnitureKind.parse(r.kind);
    return Furniture(
      id: r.id,
      roomId: r.roomId,
      kind: kind,
      name: r.name,
      width: r.width,
      depth: r.depth,
      height: r.height ?? kind.height,
      x: r.x,
      y: r.y,
      angle: r.angle,
      detected: r.detected,
    );
  }
}
