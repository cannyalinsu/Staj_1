import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/database/app_database.dart';
import '../../data/repositories/furniture_repository.dart';
import '../../data/repositories/room_repository.dart';
import '../../data/services/ar_measure_service.dart';
import '../../data/services/ar_service.dart';

/// Testlerde `overrideWithValue` ile bellek içi veritabanı verilir.
final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final roomRepositoryProvider = Provider(
  (ref) => RoomRepository(ref.watch(databaseProvider)),
);

final arServiceProvider = Provider((ref) => ArService());

final arMeasureServiceProvider = Provider((ref) => ArMeasureService());

final furnitureRepositoryProvider = Provider(
  (ref) => FurnitureRepository(ref.watch(databaseProvider)),
);
