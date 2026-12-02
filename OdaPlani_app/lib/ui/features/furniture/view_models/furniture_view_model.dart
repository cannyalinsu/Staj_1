import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../domain/fit.dart';
import '../../../../domain/geometry.dart';
import '../../../../domain/models/furniture.dart';
import '../../../../domain/plan_edit.dart';
import '../../../core/providers.dart';

final furnitureListProvider = StreamProvider.autoDispose
    .family<List<Furniture>, int>(
      (ref, roomId) => ref.watch(furnitureRepositoryProvider).watch(roomId),
    );

class FurnitureEditorState {
  const FurnitureEditorState({this.selected, this.dragging});

  final int? selected;

  /// Sürüklenen mobilyanın anlık konumu; bırakılınca kaydedilir.
  final Furniture? dragging;
}

enum AddResult { placed, rotated, noRoom }

class FurnitureViewModel extends Notifier<FurnitureEditorState> {
  FurnitureViewModel(this.roomId);
  final int roomId;

  @override
  FurnitureEditorState build() => const FurnitureEditorState();

  void select(int? id) => state = FurnitureEditorState(selected: id);

  void dragStart(Furniture f) =>
      state = FurnitureEditorState(selected: f.id, dragging: f);

  /// Sürüklenen mobilyayı zemindeki [pos] noktasına taşır (5 cm adım).
  void dragTo(Furniture start, Vec2 pos) => state = FurnitureEditorState(
    selected: start.id,
    dragging: start.copyWith(x: snapTo(pos.x, 0.05), y: snapTo(pos.y, 0.05)),
  );

  Future<void> dragEnd() async {
    final f = state.dragging;
    if (f == null) return;
    await _save(f);
    state = FurnitureEditorState(selected: f.id);
  }

  /// Odada boş yer arar (gerekirse 90° döndürerek) ve yerleştirir.
  Future<AddResult> add(
    FurnitureKind kind,
    List<Vec2> room,
    List<Furniture> items,
  ) async {
    final repo = ref.read(furnitureRepositoryProvider);
    var angle = 0.0;
    var spot = findSpot(
      room,
      items,
      kind.width,
      kind.depth,
      overlaps: kind.overlaps,
    );
    if (spot == null) {
      angle = math.pi / 2;
      spot = findSpot(
        room,
        items,
        kind.width,
        kind.depth,
        angle: angle,
        overlaps: kind.overlaps,
      );
    }
    if (spot == null) return AddResult.noRoom;
    final id = await repo.add(roomId, kind, x: spot.x, y: spot.y, angle: angle);
    state = FurnitureEditorState(selected: id);
    return angle == 0 ? AddResult.placed : AddResult.rotated;
  }

  /// [step] radyan döndürür (15°'ye yuvarlanır).
  Future<void> rotate(Furniture f, double step) =>
      _save(f.copyWith(angle: snapAngle(f.angle + step)));

  Future<void> resize(Furniture f, double width, double depth, double height) =>
      _save(f.copyWith(width: width, depth: depth, height: height));

  /// Türünü değiştirir; yeri ve açısı kalır, ölçüler türün varsayılanı olur.
  Future<void> changeKind(Furniture f, FurnitureKind kind) => _save(
    f.copyWith(
      kind: kind,
      name: kind.label,
      width: kind.width,
      depth: kind.depth,
      height: kind.height,
    ),
  );

  Future<void> delete(Furniture f) async {
    await ref.read(furnitureRepositoryProvider).delete(f.id);
    state = const FurnitureEditorState();
  }

  /// Kullanıcı dokunduğu an tahmin "onaylanmış" sayılır.
  Future<void> _save(Furniture f) =>
      ref.read(furnitureRepositoryProvider).save(f.copyWith(detected: false));
}

final furnitureViewModelProvider = NotifierProvider.autoDispose
    .family<FurnitureViewModel, FurnitureEditorState, int>(
      FurnitureViewModel.new,
    );
