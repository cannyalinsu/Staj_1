import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

@DataClassName('RoomRow')
class Rooms extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 80)();
  RealColumn get ceilingHeight => real().withDefault(const Constant(2.7))();

  /// Köşeler JSON olarak: [[x, y], ...] metre.
  TextColumn get polygon => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}

@DataClassName('FurnitureRow')
class FurnitureItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get roomId =>
      integer().references(Rooms, #id, onDelete: KeyAction.cascade)();
  TextColumn get kind => text()();
  TextColumn get name => text()();
  RealColumn get width => real()();
  RealColumn get depth => real()();

  /// Merkez, oda planı koordinatında (m).
  RealColumn get x => real()();
  RealColumn get y => real()();
  IntColumn get quarterTurns => integer().withDefault(const Constant(0))();
}

@DriftDatabase(tables: [Rooms, FurnitureItems])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
    : super(executor ?? driftDatabase(name: 'oda_plani'));

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from < 2) await m.createTable(furnitureItems);
    },
    // Oda silinince mobilyaları da silinsin (onDelete: cascade).
    beforeOpen: (_) => customStatement('PRAGMA foreign_keys = ON'),
  );
}
