import 'dart:ui' show Offset, Size;

import 'package:flutter/foundation.dart';

import '../../../../data/services/pdf_renderer_service.dart';
import '../../../../domain/models/drawing.dart';
import '../../../../domain/models/note_pdf.dart';
import '../../../core/view_models/drawing_tools.dart';

/// Parmak bu kadar (sayfa genişliğine oranla) hareket etmeden yeni nokta eklenmez.
const _minPointDistance = 0.0015;

/// Bellekte tutulacak en fazla sayfa resmi (çok sayfalı PDF'lerde bellek taşmasın).
const _maxCachedPages = 12;

/// Geri al / yinele için tek bir değişiklik: hangi sayfanın çizgileri
/// neydi, ne oldu.
class _PageChange {
  const _PageChange(this.page, this.before, this.after);

  final int page;
  final List<Stroke> before;
  final List<Stroke> after;
}

/// PDF görüntüleme ve sayfa üstüne not alma ekranının durumu.
class PdfViewerViewModel extends ChangeNotifier with DrawingTools {
  PdfViewerViewModel({
    required this._renderer,
    required this._initial,
    required this._path,
  }) : _pages = {
         for (final e in _initial.annotations.entries) e.key: e.value.strokes,
       };

  final PdfRendererService _renderer;
  final NotePdf _initial;
  final String _path;

  OpenedPdf? _pdf;
  bool _disposed = false;

  bool _isLoading = true;
  bool get isLoading => _isLoading;

  Object? _error;
  Object? get error => _error;

  String get title => _initial.title;
  int get pageCount => _pdf?.pageCount ?? 0;
  Size pageSize(int page) => _pdf!.pageSize(page);

  Future<void> load() async {
    try {
      _pdf = await _renderer.open(_path);
    } catch (e) {
      _error = e;
    }
    _isLoading = false;
    _notify();
  }

  // ---- Sayfa resimleri ----

  final _imageCache = <(int, int), Future<Uint8List>>{};

  /// Sayfanın [widthPx] genişliğindeki resmi. Aynı sayfa tekrar istenirse
  /// önbellekten gelir; en eski sayfalar önbellekten düşer.
  Future<Uint8List> pageImage(int page, int widthPx) {
    final key = (page, widthPx);
    final cached = _imageCache.remove(key);
    if (cached != null) return _imageCache[key] = cached; // en sona taşı
    if (_imageCache.length >= _maxCachedPages) {
      _imageCache.remove(_imageCache.keys.first);
    }
    return _imageCache[key] = _pdf!.renderPage(page, widthPx);
  }

  // ---- Not alma modu ----

  bool _isAnnotating = false;

  /// Açıkken tek parmak sayfaya çizer (kaydırma kapalı); kapalıyken kaydırılır.
  bool get isAnnotating => _isAnnotating;

  void toggleAnnotating() {
    _isAnnotating = !_isAnnotating;
    _activePage = null;
    _activeStroke = null;
    notifyListeners();
  }

  // ---- Darbeler (koordinatlar sayfa genişliğine oranlı) ----

  Map<int, List<Stroke>> _pages;

  List<Stroke> strokesOf(int page) => _pages[page] ?? const [];

  int? _activePage;
  Stroke? _activeStroke;

  /// [page] sayfasında o an çizilmekte olan darbe.
  Stroke? activeStrokeOf(int page) =>
      page == _activePage ? _activeStroke : null;

  final List<_PageChange> _undoStack = [];
  final List<_PageChange> _redoStack = [];
  bool get canUndo => _undoStack.isNotEmpty;
  bool get canRedo => _redoStack.isNotEmpty;

  void startStroke(int page, Offset point) {
    if (!_isAnnotating) return;
    _activePage = page;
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
    final page = _activePage;
    _activeStroke = null;
    _activePage = null;
    if (active == null || page == null) return;
    _apply(page, [...strokesOf(page), active]);
  }

  void cancelStroke() {
    if (_activeStroke == null) return;
    _activeStroke = null;
    _activePage = null;
    notifyListeners();
  }

  void clearPage(int page) {
    if (strokesOf(page).isEmpty) return;
    _apply(page, const []);
  }

  void undo() {
    if (!canUndo) return;
    final change = _undoStack.removeLast();
    _redoStack.add(change);
    _set(change.page, change.before);
  }

  void redo() {
    if (!canRedo) return;
    final change = _redoStack.removeLast();
    _undoStack.add(change);
    _set(change.page, change.after);
  }

  void _apply(int page, List<Stroke> after) {
    _undoStack.add(_PageChange(page, strokesOf(page), after));
    _redoStack.clear();
    _set(page, after);
  }

  void _set(int page, List<Stroke> strokes) {
    _pages = {..._pages, page: strokes};
    notifyListeners();
  }

  // ---- Sonuç ----

  /// Ekran kapanırken nota yazılacak PDF bilgisi. Değişiklik yoksa ilk hali.
  NotePdf get result {
    final annotations = <int, Drawing>{};
    for (final MapEntry(key: page, value: strokes) in _pages.entries) {
      final drawing = Drawing(
        strokes: strokes,
        aspectRatio: _aspectOf(page),
        paper: PaperStyle.blank,
      );
      if (!drawing.isEmpty) annotations[page] = drawing;
    }
    final updated = _initial.copyWith(annotations: annotations);
    return updated == _initial ? _initial : updated;
  }

  double _aspectOf(int page) {
    final pdf = _pdf;
    if (pdf != null && page <= pdf.pageCount) {
      final size = pdf.pageSize(page);
      return size.height / size.width;
    }
    return _initial.annotations[page]?.aspectRatio ?? 1.414;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _pdf?.close();
    super.dispose();
  }
}
