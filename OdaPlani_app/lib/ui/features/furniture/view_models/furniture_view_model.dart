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

  /// [start] sürükleme başındaki mobilya, [delta] dünya biriminde kayma.
  void dragUpdate(Furniture start, Vec2 delta) => state = FurnitureEditorState(
    selected: start.id,
    dragging: start.copyWith(
      x: snapTo(start.x + delta.x, 0.05),
      y: snapTo(start.y + delta.y, 0.05),
    ),
  );

  Future<void> dragEnd() async {
    final f = state.dragging;
    if (f == null) return;
    await ref.read(furnitureRepositoryProvider).save(f);
    state = FurnitureEditorState(selected: f.id);
  }

  /// Odada boş yer arar (gerekirse 90° döndürerek) ve yerleştirir.
  Future<AddResult> add(
    FurnitureKind kind,
    List<Vec2> room,
    List<Furniture> items,
  ) async {
    final repo = ref.read(furnitureRepositoryProvider);
    var turned = false;
    var spot = findSpot(
      room,
      items,
      kind.width,
      kind.depth,
      overlaps: kind.overlaps,
    );
    if (spot == null) {
      spot = findSpot(
        room,
        items,
        kind.depth,
        kind.width,
        overlaps: kind.overlaps,
      );
      turned = spot != null;
    }
    if (spot == null) return AddResult.noRoom;
    final id = await repo.add(
      roomId,
      kind,
      x: spot.x,
      y: spot.y,
      quarterTurns: turned ? 1 : 0,
    );
    state = FurnitureEditorState(selected: id);
    return turned ? AddResult.rotated : AddResult.placed;
  }

  Future<void> rotate(Furniture f) => ref
      .read(furnitureRepositoryProvider)
      .save(f.copyWith(quarterTurns: (f.quarterTurns + 1) % 4));

  Future<void> resize(Furniture f, double width, double depth) => ref
      .read(furnitureRepositoryProvider)
      .save(f.copyWith(width: width, depth: depth));

  Future<void> delete(Furniture f) async {
    await ref.read(furnitureRepositoryProvider).delete(f.id);
    state = const FurnitureEditorState();
  }
}

final furnitureViewModelProvider = NotifierProvider.autoDispose
    .family<FurnitureViewModel, FurnitureEditorState, int>(
      FurnitureViewModel.new,
    );
