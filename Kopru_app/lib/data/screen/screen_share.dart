import 'dart:async';
import 'dart:math';

import '../../domain/protocol/packet.dart';
import 'screen_source.dart';

/// Bilgisayar tarafı: ekran karelerini telefona akıtır. Telefon her kareyi
/// [ScreenAck] ile onaylar; yoldaki kare [maxInFlight]'ı geçmez, yavaş
/// ağda kareler birikmez, gecikme büyümez. Değişmeyen ekran yollanmaz.
class ScreenShare {
  ScreenShare({
    required this.source,
    required this.send,
    this.fps = 15,
    this.maxInFlight = 2,
  });

  final ScreenSource source;
  final Future<void> Function(Packet p) send;
  final int fps;
  final int maxInFlight;

  var _active = false;
  var _maxWidth = 1280;
  var _quality = 60;
  var _seq = 0;
  final _inFlight = <int>{};
  Completer<void>? _slot;
  var _fresh = true;

  bool get active => _active;

  void start({required int maxWidth, required int quality}) {
    _maxWidth = maxWidth.clamp(320, 2560);
    _quality = quality.clamp(20, 90);
    _fresh = true;
    if (_active) return;
    _active = true;
    _inFlight.clear();
    unawaited(_loop());
  }

  void ack(int seq) {
    _inFlight.remove(seq);
    final s = _slot;
    if (s != null && !s.isCompleted) s.complete();
  }

  void stop() {
    _active = false;
    ack(-1);
  }

  Future<void> _loop() async {
    final interval = Duration(microseconds: 1000000 ~/ fps);
    while (_active) {
      final started = DateTime.now();
      if (_inFlight.length >= maxInFlight) {
        final s = _slot = Completer<void>();
        // Onay gelmezse (kayıp ya da takılma) bir süre sonra baştan.
        await s.future.timeout(
          const Duration(seconds: 3),
          onTimeout: _inFlight.clear,
        );
        continue;
      }
      try {
        final cap = await source.capture(
          maxWidth: _maxWidth,
          quality: _quality,
          fresh: _fresh,
        );
        final jpeg = cap.jpeg;
        if (_active && jpeg != null) {
          _fresh = false;
          final seq = ++_seq;
          _inFlight.add(seq);
          await send(
            ScreenFrame(
              seq,
              min(cap.screenWidth, 65535),
              min(cap.screenHeight, 65535),
              jpeg,
            ),
          );
        }
      } on Object {
        // Kanal kapandı ya da yakalama başarısız: dur.
        _active = false;
        break;
      }
      final spent = DateTime.now().difference(started);
      if (spent < interval) await Future<void>.delayed(interval - spent);
    }
  }
}
