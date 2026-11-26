import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart';

import '../../../../domain/models/drawing.dart';

/// Kalem renk paleti (ARGB).
const drawingColors = <int>[
  0xFF1F1F1F, // siyah
  0xFF1E5EFF, // mavi
  0xFFE53935, // kırmızı
  0xFF2E7D32, // yeşil
  0xFFFFD600, // sarı (fosforlu kalem için ideal)
  0xFF8E24AA, // mor
];

/// Kalem kalınlıkları (sayfa genişliğine oranla): ince, orta, kalın.
const penWidths = <double>[0.004, 0.008, 0.014];

const _highlighterWidth = 0.035;
const _eraserWidth = 0.05;

/// Parmak bu kadar (sayfa genişliğine oranla) hareket etmeden yeni nokta
/// eklenmez; gereksiz veri birikmesini önler.
const _minPointDistance = 0.0015;

/// Çizim ekranının durumunu yönetir: araçlar, darbeler, geri al / yinele.
class DrawingViewModel extends ChangeNotifier {
  DrawingViewModel({
    Drawing? initial,
    PaperStyle defaultPaper = PaperStyle.lined,
    this._onPaperChanged,
  })  : _initial = initial,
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
  bool get hasVisibleStrokes => _strokes.any((s) => s.tool != StrokeTool.eraser);

  /// O an parmağın altında çizilmekte olan darbe.
  Stroke? _activeStroke;
  Stroke? get activeStroke => _activeStroke;

  // ---- Sayfa ----

  double? _aspectRatio;

  /// Sayfanın yükseklik/genişlik oranı. Yeni çizimde ekran ilk
  /// çizildiğinde [ensureAspectRatio] ile belirlenir.
  double? get aspectRatio => _aspectRatio;

  void ensureAspectRatio(double value) {
    _aspectRatio ??= value;
  }

  PaperStyle _paper;
  PaperStyle get paper => _paper;

  void setPaper(PaperStyle paper) {
    if (paper == _paper) return;
    _paper = paper;
    _onPaperChanged?.call(paper);
    notifyListeners();
  }

  // ---- Araçlar ----

  StrokeTool _tool = StrokeTool.pen;
  StrokeTool get tool => _tool;

  int _penColor = drawingColors.first;
  int _highlighterColor = drawingColors[4];

  /// Seçili aracın rengi (silgide anlamsız).
  int get color => _tool == StrokeTool.highlighter ? _highlighterColor : _penColor;

  int _penWidthIndex = 1;
  int get penWidthIndex => _penWidthIndex;

  void selectTool(StrokeTool tool) {
    if (tool == _tool) return;
    _tool = tool;
    notifyListeners();
  }

  void selectColor(int color) {
    if (_tool == StrokeTool.highlighter) {
      _highlighterColor = color;
    } else {
      _penColor = color;
      // Silgideyken renk seçilirse kaleme geç.
      _tool = StrokeTool.pen;
    }
    notifyListeners();
  }

  void selectPenWidth(int index) {
    _penWidthIndex = index;
    if (_tool == StrokeTool.eraser) _tool = StrokeTool.pen;
    notifyListeners();
  }

  double get _strokeWidth => switch (_tool) {
        StrokeTool.pen => penWidths[_penWidthIndex],
        StrokeTool.highlighter => _highlighterWidth,
        StrokeTool.eraser => _eraserWidth,
      };

  // ---- Çizim (koordinatlar sayfa genişliğine oranlı) ----

  void startStroke(Offset point) {
    _activeStroke = Stroke(
      tool: _tool,
      color: color,
      width: _strokeWidth,
      points: [point],
    );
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
