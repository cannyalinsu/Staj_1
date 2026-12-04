import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../domain/protocol/packet.dart';
import '../../remote/view_models/remote_view_model.dart';

class ControlState {
  const ControlState({
    this.speed = 1.6,
    this.naturalScroll = true,
    this.mods = const {},
    this.presentingSince,
    this.slide = 1,
    this.targetMinutes = 10,
  });

  /// İmleç hız çarpanı (1..3).
  final double speed;

  /// Doğal kaydırma: parmak yukarı gidince sayfa aşağı iner.
  final bool naturalScroll;

  /// Klavyede basılı tutulan (yapışkan) değiştirici tuşlar.
  final Set<Modifier> mods;
  final DateTime? presentingSince;
  final int slide;
  final int targetMinutes;

  ControlState copyWith({
    double? speed,
    bool? naturalScroll,
    Set<Modifier>? mods,
    DateTime? presentingSince,
    bool clearPresenting = false,
    int? slide,
    int? targetMinutes,
  }) => ControlState(
    speed: speed ?? this.speed,
    naturalScroll: naturalScroll ?? this.naturalScroll,
    mods: mods ?? this.mods,
    presentingSince: clearPresenting
        ? null
        : presentingSince ?? this.presentingSince,
    slide: slide ?? this.slide,
    targetMinutes: targetMinutes ?? this.targetMinutes,
  );
}

/// Touchpad, klavye ve sunum komutlarını pakete çevirip yollar.
class ControlViewModel extends Notifier<ControlState> {
  @override
  ControlState build() => const ControlState();

  void _send(Packet p) => ref.read(remoteViewModelProvider.notifier).send(p);

  // --- Touchpad

  /// Hızlı harekette ivme: yavaşken hassas, hızlıyken uzağa.
  void move(double dx, double dy) {
    final v = math.sqrt(dx * dx + dy * dy);
    final gain = state.speed * (1 + math.min(v, 40) / 25);
    _send(PointerMove(dx * gain, dy * gain));
  }

  void scroll(double dx, double dy) {
    final s = state.naturalScroll ? -1.0 : 1.0;
    _send(Scroll(dx * s, dy * s));
  }

  void click(MouseButton b) {
    HapticFeedback.selectionClick();
    _send(Click(b));
  }

  void button(MouseButton b, bool down) {
    if (down) HapticFeedback.lightImpact();
    _send(ButtonState(b, down: down));
  }

  void setSpeed(double v) => state = state.copyWith(speed: v.clamp(1, 3));

  void toggleNaturalScroll() =>
      state = state.copyWith(naturalScroll: !state.naturalScroll);

  // --- Klavye

  void type(String text) {
    if (text.isEmpty) return;
    // Yapışkan Ctrl/Alt/Win varken harf kısayol olarak gider (Ctrl+C).
    if (state.mods.isNotEmpty && text.length == 1) {
      final k = text.toLowerCase();
      if (Keys.isValid(k)) {
        press(k);
        return;
      }
    }
    _send(TypeText(text));
  }

  void backspace(int count) {
    for (var i = 0; i < count; i++) {
      _send(const KeyPress(Keys.backspace));
    }
  }

  /// Tek tuş; yapışkan değiştiriciler eklenip bırakılır.
  void press(String key) {
    HapticFeedback.selectionClick();
    _send(KeyPress(key, mods: state.mods));
    if (state.mods.isNotEmpty) state = state.copyWith(mods: const {});
  }

  void shortcut(String key, Set<Modifier> mods) {
    HapticFeedback.selectionClick();
    _send(KeyPress(key, mods: mods));
  }

  void toggleMod(Modifier m) {
    final mods = {...state.mods};
    mods.contains(m) ? mods.remove(m) : mods.add(m);
    state = state.copyWith(mods: mods);
  }

  // --- Sunum

  void startPresentation() {
    HapticFeedback.mediumImpact();
    _send(const KeyPress(Keys.f5));
    state = state.copyWith(presentingSince: DateTime.now(), slide: 1);
  }

  void endPresentation() {
    HapticFeedback.mediumImpact();
    _send(const KeyPress(Keys.escape));
    state = state.copyWith(clearPresenting: true);
  }

  void nextSlide() {
    HapticFeedback.lightImpact();
    _send(const KeyPress(Keys.right));
    state = state.copyWith(slide: state.slide + 1);
  }

  void previousSlide() {
    HapticFeedback.lightImpact();
    _send(const KeyPress(Keys.left));
    state = state.copyWith(slide: math.max(1, state.slide - 1));
  }

  /// PowerPoint ve çoğu sunum aracında "b" ekranı karartır / geri açar.
  void blackScreen() {
    HapticFeedback.selectionClick();
    _send(const KeyPress('b'));
  }

  void setTarget(int minutes) => state = state.copyWith(targetMinutes: minutes);
}

final controlViewModelProvider =
    NotifierProvider<ControlViewModel, ControlState>(ControlViewModel.new);
