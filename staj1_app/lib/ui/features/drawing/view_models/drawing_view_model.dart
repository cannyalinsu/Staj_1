import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart';

import '../../../../domain/models/drawing.dart';
import '../../../core/view_models/drawing_tools.dart';

export '../../../core/view_models/drawing_tools.dart';

/// Parmak bu kadar (sayfa genişliğine oranla) hareket etmeden yeni nokta
/// eklenmez; gereksiz veri birikmesini önler.
const _minPointDistance = 0.0015;

/// Çizim ekranının durumunu yönetir: araçlar, darbeler, geri al / yinele.
class DrawingViewModel extends ChangeNotifier with DrawingTools {
  DrawingViewModel({
    Drawing? initial,
    PaperStyle defaultPaper = PaperStyle.lined,
    this._onPaperChanged,
  }) : _initial = initial,
       _strokes = initial?.strokes ?? const [],
       _aspectRatio = initial?.aspectRatio,
       _paper = initial?.paper ?? defaultPaper;

  final Drawing? _initial;

  /// Kullanıcı kağıt türünü değiştirince çağrılır (son seçimi hatırlamak için).
  final ValueChanged<PaperStyle>? _onPaperChanged;

  // ---- Darbeler ve geçmiş ----

  List<Stroke> _strokes;

  /// Bitmiş darbeler. Her değişiklikte yeni bir liste oluşturulur
  /// (ressamın önbelleği bu sayede değişikliği anlar).
  List<Stroke> get strokes => _strokes;

  final List<List<Stroke>> _undoStack = [];
  final List<List<Stroke>> _redoStack = [];

  bool get canUndo => _undoStack.isNotEmpty;
  bool get canRedo => _redoStack.isNotEmpty;
  bool get hasVisibleStrokes =>
      _strokes.any((s) => s.tool != StrokeTool.eraser);

  /// O an parmağın altında çizilmekte olan darbe.
  Stroke? _activeStroke;
  Stroke? get activeStroke => _activeStroke;

  // ---- Sayfa ----

  double? _aspectRatio;

  /// Sayfanın yükseklik/genişlik oranı. Yeni çizimde ekran ilk
  /// çizildiğinde [ensureAspectRatio] ile belirlenir.
  double? get aspectRatio => _aspectRatio;

  /// Ekran sayfadan uzunsa sayfa aşağı doğru uzar; darbeler genişliğe göre
  /// saklandığı için çizim bozulmaz (başka telefonda açılan çizim de ekranı
  /// doldurur). Sayfa hiçbir zaman kısalmaz, yani çizim kesilmez.
  void ensureAspectRatio(double value) {
    final current = _aspectRatio;
    if (current == null || value > current) _aspectRatio = value;
  }

  PaperStyle _paper;
  PaperStyle get paper => _paper;

  void setPaper(PaperStyle paper) {
    if (paper == _paper) return;
    _paper = paper;
    _onPaperChanged?.call(paper);
    notifyListeners();
  }

  // ---- Çizim (koordinatlar sayfa genişliğine oranlı) ----

  void startStroke(Offset point) {
    _activeStroke = newStroke(point);
    notifyListeners();
  }

  void extendStroke(Offset point) {
    final active = _activeStroke;
    if (active == null) return;
    if ((point - active.points.last).distance < _minPointDistance) return;
    _activeStroke = active.addPoint(point);
    notifyListeners();
  }

  void endStroke() {
    final active = _activeStroke;
    if (active == null) return;
    _activeStroke = null;
    _commit([..._strokes, active]);
  }

  /// Çizim iptal edildi (ör. ikinci parmak ekrana değdi).
  void cancelStroke() {
    if (_activeStroke == null) return;
    _activeStroke = null;
    notifyListeners();
  }

  void clear() {
    if (_strokes.isEmpty) return;
    _commit(const []);
  }

  void undo() {
    if (!canUndo) return;
    _redoStack.add(_strokes);
    _strokes = _undoStack.removeLast();
    notifyListeners();
  }

  void redo() {
    if (!canRedo) return;
    _undoStack.add(_strokes);
    _strokes = _redoStack.removeLast();
    notifyListeners();
  }

  void _commit(List<Stroke> next) {
    _undoStack.add(_strokes);
    _redoStack.clear();
    _strokes = next;
    notifyListeners();
  }

  // ---- Sonuç ----

  /// Ekran kapanırken nota yazılacak çizim. Görünür bir şey yoksa `null`
  /// (nottan çizim kaldırılır). Hiç değişiklik yapılmadıysa ilk çizim döner.
  Drawing? get result {
    if (!hasVisibleStrokes) return null;
    final initial = _initial;
    if (initial != null &&
        identical(_strokes, initial.strokes) &&
        _paper == initial.paper) {
      return initial;
    }
    return Drawing(
      strokes: _strokes,
      aspectRatio: _aspectRatio ?? 1.4,
      paper: _paper,
    );
  }
}
