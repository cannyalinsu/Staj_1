import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oda_plani/data/database/app_database.dart';
import 'package:oda_plani/data/repositories/furniture_repository.dart';
import 'package:oda_plani/data/repositories/room_repository.dart';
import 'package:oda_plani/domain/models/furniture.dart';
import 'package:oda_plani/domain/geometry.dart';

void main() {
  late AppDatabase db;
  late RoomRepository repo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = RoomRepository(db);
  });
  tearDown(() => db.close());

  test('oda ekle, ölç, sil', () async {
    final id = await repo.create('  Salon ', ceilingHeight: 2.8);
    var room = (await repo.watch(id).first)!;
    expect(room.name, 'Salon');
    expect(room.isMeasured, isFalse);

    await repo.update(
      id,
      polygon: const [Vec2(0, 0), Vec2(5, 0), Vec2(5, 4), Vec2(0, 4)],
    );
    room = (await repo.watch(id).first)!;
    expect(room.area, 20);
    expect(room.wallArea, closeTo(18 * 2.8, 1e-9));

    await repo.delete(id);
    expect(await repo.watchAll().first, isEmpty);
  });

  test('oda silinince mobilyaları da silinir', () async {
    final furniture = FurnitureRepository(db);
    final id = await repo.create('Yatak odası');
    final fid = await furniture.add(id, FurnitureKind.doubleBed, x: 1, y: 1);
    var items = await furniture.watch(id).first;
    expect(items.single.id, fid);
    await furniture.save(items.single.copyWith(quarterTurns: 1, x: 2));
    items = await furniture.watch(id).first;
    expect(items.single.spanX, 2.0);
    await repo.delete(id);
    expect(await furniture.watch(id).first, isEmpty);
  });
}
