import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../domain/geometry.dart';
import '../../../../domain/plan_edit.dart';
import '../../../core/providers.dart';

class PlanEditorState {
  const PlanEditorState({
    required this.points,
    this.history = const [],
    this.selected,
    this.dirty = false,
  });

  final List<Vec2> points;
  final List<List<Vec2>> history;
  final int? selected;
  final bool dirty;

  double get area => polygonArea(points);
}

class PlanEditorViewModel extends AsyncNotifier<PlanEditorState> {
  PlanEditorViewModel(this.roomId);
  final int roomId;

  @override
  Future<PlanEditorState> build() async {
    final room = await ref.read(roomRepositoryProvider).watch(roomId).first;
    return PlanEditorState(points: room?.polygon ?? const []);
  }

  PlanEditorState get _s => state.requireValue;

  void _commit(List<Vec2> pts, {int? selected, bool keepHistory = false}) {
    state = AsyncData(
      PlanEditorState(
        points: pts,
        history: keepHistory ? _s.history : [..._s.history, _s.points],
        selected: selected,
        dirty: true,
      ),
    );
  }

  void select(int? i) => state = AsyncData(
    PlanEditorState(
      points: _s.points,
      history: _s.history,
      selected: i,
      dirty: _s.dirty,
    ),
  );

  /// Sürükleme başında geçmişe bir kayıt atar; ara adımlar geçmişe yazılmaz.
  void beginDrag(int i) => _commit(_s.points, selected: i);

  void dragTo(int i, Vec2 p) {
    final next = moveCorner(_s.points, i, p);
    if (selfIntersects(next)) return;
    _commit(next, selected: i, keepHistory: true);
  }

  /// Kenar ortasına köşe ekler ve yeni köşenin indeksini döndürür.
  int insert(int edge) {
    _commit(insertCorner(_s.points, edge), selected: edge + 1);
    return edge + 1;
  }

  void removeSelected() {
    final i = _s.selected;
    if (i == null || _s.points.length <= 3) return;
    _commit(removeCorner(_s.points, i));
  }

  void setLength(int edge, double meters) {
    final next = setEdgeLength(_s.points, edge, meters);
    if (selfIntersects(next)) return;
    _commit(next);
  }

  void square() => _commit(squareUp(_s.points));

  void undo() {
    final h = _s.history;
    if (h.isEmpty) return;
    state = AsyncData(
      PlanEditorState(
        points: h.last,
        history: h.sublist(0, h.length - 1),
        dirty: true,
      ),
    );
  }

  /// Değişiklikleri atar (çıkışta PopScope engeli kalksın diye).
  void discard() => state = AsyncData(PlanEditorState(points: _s.points));

  Future<void> save() async {
    await ref
        .read(roomRepositoryProvider)
        .update(roomId, polygon: normalized(_s.points));
    state = AsyncData(PlanEditorState(points: _s.points));
  }
}

final planEditorProvider = AsyncNotifierProvider.autoDispose
    .family<PlanEditorViewModel, PlanEditorState, int>(PlanEditorViewModel.new);
