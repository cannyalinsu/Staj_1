import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../domain/protocol/packet.dart';
import '../../remote/view_models/remote_view_model.dart';

enum ScreenPhase { off, waiting, live, stopped }

class ScreenViewState {
  const ScreenViewState({
    this.phase = ScreenPhase.off,
    this.frame,
    this.screenWidth = 16,
    this.screenHeight = 9,
    this.message,
    this.fps = 0,
  });

  final ScreenPhase phase;

  /// Son kare (JPEG).
  final Uint8List? frame;

  /// Bilgisayar ekranının fiziksel boyutu; oran için.
  final int screenWidth;
  final int screenHeight;

  /// Durma nedeni (bilgisayar reddetti, Wi-Fi dışında...).
  final String? message;
  final int fps;

  double get aspect => screenWidth / screenHeight;
}

/// Telefon tarafı ekran yansıtma: kareleri alır, onaylar; dokunuşları
/// bilgisayarda fare olayına çevirir. Koordinatlar 0..1 (ekrana göre).
class ScreenViewModel extends Notifier<ScreenViewState> {
  RemoteViewModel get _remote => ref.read(remoteViewModelProvider.notifier);

  var _frames = 0;
  Timer? _fpsTimer;

  @override
  ScreenViewState build() {
    final sub = _remote.incoming.listen(_onPacket);
    ref.listen(remoteViewModelProvider.select((s) => s.phase), (_, phase) {
      if (phase != LinkPhase.connected && state.phase != ScreenPhase.off) {
        _end('Bağlantı koptu.');
      }
    });
    ref.onDispose(() {
      sub.cancel();
      _fpsTimer?.cancel();
    });
    return const ScreenViewState();
  }

  /// [maxWidth]: istenen en büyük genişlik (telefon ekranının pikseli).
  void start({required int maxWidth}) {
    if (ref.read(remoteViewModelProvider).viaRelay) {
      _end('Ekran yansıtma yalnız aynı Wi-Fi ağında çalışır.');
      return;
    }
    final sent = _remote.send(
      ScreenStart(maxWidth: maxWidth.clamp(640, 1600), quality: 60),
    );
    if (!sent) {
      _end('Bilgisayara bağlı değil.');
      return;
    }
    state = ScreenViewState(
      phase: ScreenPhase.waiting,
      screenWidth: state.screenWidth,
      screenHeight: state.screenHeight,
    );
    _fpsTimer?.cancel();
    _fpsTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (state.phase == ScreenPhase.live && state.fps != _frames) {
        state = _copy(fps: _frames);
      }
      _frames = 0;
    });
  }

  void stop() {
    if (state.phase == ScreenPhase.waiting || state.phase == ScreenPhase.live) {
      _remote.send(const ScreenStop());
    }
    _fpsTimer?.cancel();
    state = const ScreenViewState();
  }

  void _onPacket(Packet p) {
    switch (p) {
      case ScreenFrame():
        if (state.phase != ScreenPhase.waiting &&
            state.phase != ScreenPhase.live) {
          return;
        }
        // Önce onay: bilgisayar bir sonraki kareyi hazırlamaya başlasın.
        _remote.send(ScreenAck(p.seq));
        _frames++;
        state = ScreenViewState(
          phase: ScreenPhase.live,
          frame: p.jpeg,
          screenWidth: p.screenWidth,
          screenHeight: p.screenHeight,
          fps: state.fps,
        );
      case ScreenStop(:final reason):
        if (state.phase != ScreenPhase.off) _end(reason ?? 'Durduruldu.');
      default:
    }
  }

  void _end(String message) {
    _fpsTimer?.cancel();
    state = ScreenViewState(
      phase: ScreenPhase.stopped,
      frame: state.frame,
      screenWidth: state.screenWidth,
      screenHeight: state.screenHeight,
      message: message,
    );
  }

  ScreenViewState _copy({int? fps}) => ScreenViewState(
    phase: state.phase,
    frame: state.frame,
    screenWidth: state.screenWidth,
    screenHeight: state.screenHeight,
    message: state.message,
    fps: fps ?? state.fps,
  );

  // --- Dokunuşlar (x, y: 0..1)

  void tap(Offset at) {
    HapticFeedback.selectionClick();
    _remote
      ..send(PointerTo(at.dx, at.dy))
      ..send(const Click(MouseButton.left));
  }

  void doubleTap(Offset at) {
    HapticFeedback.selectionClick();
    _remote
      ..send(PointerTo(at.dx, at.dy))
      ..send(const Click(MouseButton.left, count: 2));
  }

  void rightClick(Offset at) {
    HapticFeedback.mediumImpact();
    _remote
      ..send(PointerTo(at.dx, at.dy))
      ..send(const Click(MouseButton.right));
  }

  void dragStart(Offset at) {
    HapticFeedback.lightImpact();
    _remote
      ..send(PointerTo(at.dx, at.dy))
      ..send(const ButtonState(MouseButton.left, down: true));
  }

  void dragTo(Offset at) => _remote.send(PointerTo(at.dx, at.dy));

  void dragEnd() =>
      _remote.send(const ButtonState(MouseButton.left, down: false));

  /// İçerik parmağı izler (doğal kaydırma); telefon pikseli.
  void scroll(Offset fingerDelta) =>
      _remote.send(Scroll(-fingerDelta.dx / 2, -fingerDelta.dy / 2));
}

final screenViewModelProvider =
    NotifierProvider.autoDispose<ScreenViewModel, ScreenViewState>(
      ScreenViewModel.new,
    );
