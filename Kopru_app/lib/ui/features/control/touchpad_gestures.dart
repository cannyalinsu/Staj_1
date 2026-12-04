import 'dart:math' as math;
import 'dart:ui';

import '../../../domain/protocol/keys.dart';

/// Ham dokunma olaylarını dizüstü touchpad hareketlerine çevirir:
/// - tek parmak kaydır: imleç
/// - tek dokunuş: sol tık; iki parmak dokunuş: sağ tık; üç: orta tık
/// - iki parmak kaydır: tekerlek
/// - dokun, bırak, hemen basılı tutup kaydır: sürükle
class TouchpadGestures {
  TouchpadGestures({
    required this.onMove,
    required this.onScroll,
    required this.onClick,
    required this.onButton,
  });

  final void Function(double dx, double dy) onMove;
  final void Function(double dx, double dy) onScroll;
  final void Function(MouseButton button) onClick;
  final void Function(MouseButton button, bool down) onButton;

  static const tapTimeout = Duration(milliseconds: 220);
  static const dragWindow = Duration(milliseconds: 260);
  static const slop = 10.0;

  final _points = <int, _Point>{};
  var _maxCount = 0;
  var _moved = false;
  var _dragging = false;
  Duration _start = Duration.zero;
  Duration? _lastTapUp;
  Offset? _lastTapAt;

  /// Ekrandaki parmak sayısı (arayüzdeki parıltılar için).
  Iterable<Offset> get fingers => _points.values.map((p) => p.last);

  void down(int id, Offset at, Duration time) {
    if (_points.isEmpty) {
      _maxCount = 0;
      _moved = false;
      _start = time;
      final last = _lastTapUp;
      if (last != null &&
          time - last < dragWindow &&
          (at - _lastTapAt!).distance < 48) {
        _dragging = true;
        onButton(MouseButton.left, true);
      }
    }
    _points[id] = _Point(at);
    _maxCount = math.max(_maxCount, _points.length);
  }

  void move(int id, Offset at) {
    final p = _points[id];
    if (p == null) return;
    final d = at - p.last;
    p.last = at;
    if ((at - p.start).distance > slop) _moved = true;
    if (_maxCount == 1) {
      onMove(d.dx, d.dy);
    } else if (_points.length == 2) {
      // İki parmağın ortalaması: her parmak yarısını katar.
      onScroll(d.dx / 2, d.dy / 2);
    }
  }

  void up(int id, Duration time) {
    final p = _points.remove(id);
    if (p == null || _points.isNotEmpty) return;
    final quick = time - _start < tapTimeout;
    if (_dragging) {
      _dragging = false;
      _lastTapUp = null;
      onButton(MouseButton.left, false);
    } else if (!_moved && quick) {
      final button = switch (_maxCount) {
        1 => MouseButton.left,
        2 => MouseButton.right,
        _ => MouseButton.middle,
      };
      onClick(button);
      _lastTapUp = _maxCount == 1 ? time : null;
      _lastTapAt = p.start;
    } else {
      _lastTapUp = null;
    }
  }

  void cancel(int id) {
    _points.remove(id);
    if (_points.isEmpty && _dragging) {
      _dragging = false;
      onButton(MouseButton.left, false);
    }
  }
}

class _Point {
  _Point(this.start) : last = start;
  final Offset start;
  Offset last;
}
