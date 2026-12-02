import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oda_plani/data/database/app_database.dart';
import 'package:oda_plani/data/repositories/room_repository.dart';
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
}
