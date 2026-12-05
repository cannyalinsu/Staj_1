import '../../domain/protocol/packet.dart';
import 'input_sink.dart';

/// Telefondan gelen giriş paketlerini [InputSink] çağrılarına çevirir.
/// Kesirli hareketleri biriktirir; yavaş parmak hareketi kaybolmaz.
class InputDispatcher {
  InputDispatcher(this.sink);

  final InputSink sink;

  /// Telefon pikseli başına tekerlek birimi (≈30 px = bir çentik).
  static const wheelPerPixel = 4.0;

  /// Tek pakette izin verilen en büyük hareket; bozuk veriye karşı sınır.
  static const _maxStep = 600.0;

  double _mx = 0, _my = 0, _wx = 0, _wy = 0;

  /// Giriş paketiyse işler ve true döner.
  bool handle(Packet p) {
    switch (p) {
      case PointerMove(:final dx, :final dy):
        _mx += dx.clamp(-_maxStep, _maxStep);
        _my += dy.clamp(-_maxStep, _maxStep);
        final ix = _mx.truncate(), iy = _my.truncate();
        if (ix != 0 || iy != 0) {
          _mx -= ix;
          _my -= iy;
          sink.move(ix, iy);
        }
      case PointerTo(:final x, :final y):
        if (x.isFinite && y.isFinite) {
          sink.moveTo(x.clamp(0.0, 1.0), y.clamp(0.0, 1.0));
        }
      case ButtonState(:final button, :final down):
        sink.button(button, down: down);
      case Click(:final button, :final count):
        sink.click(button, count);
      case Scroll(:final dx, :final dy):
        // Pozitif y = sayfa aşağı; Windows tekerleğinde aşağı negatif.
        _wy -= dy.clamp(-_maxStep, _maxStep) * wheelPerPixel;
        _wx += dx.clamp(-_maxStep, _maxStep) * wheelPerPixel;
        final v = _wy.truncate(), h = _wx.truncate();
        if (v != 0 || h != 0) {
          _wy -= v;
          _wx -= h;
          sink.wheel(v, h);
        }
      case TypeText(:final text):
        if (text.isNotEmpty && text.length <= 2000) sink.type(text);
      case KeyPress(:final key, :final mods):
        if (Keys.isValid(key)) sink.press(key, mods);
      default:
        return false;
    }
    return true;
  }
}
