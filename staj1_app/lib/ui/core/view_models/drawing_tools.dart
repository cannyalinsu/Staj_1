import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart';

import '../../../domain/models/drawing.dart';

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

/// Çizim araçlarının seçimi: araç, renk, kalınlık.
///
/// Hem el yazısı ekranı hem de PDF üzerine not alma ekranı bu karışımı
/// (mixin) kullanır; böylece araç çubuğu ikisinde de aynı şekilde çalışır.
mixin DrawingTools on ChangeNotifier {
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

  /// Seçili araçla çizilecek darbenin kalınlığı.
  double get strokeWidth => switch (_tool) {
        StrokeTool.pen => penWidths[_penWidthIndex],
        StrokeTool.highlighter => _highlighterWidth,
        StrokeTool.eraser => _eraserWidth,
      };

  /// Seçili araçla yeni bir darbe başlatır.
  Stroke newStroke(Offset start) =>
      Stroke(tool: _tool, color: color, width: strokeWidth, points: [start]);
}
