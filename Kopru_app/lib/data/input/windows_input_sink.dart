import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

import '../../domain/protocol/keys.dart';
import 'input_sink.dart';

/// Windows `SendInput` ile gerçek fare ve klavye olayları üretir.
class WindowsInputSink implements InputSink {
  @override
  void move(int dx, int dy) => _mouse([(MOUSEEVENTF_MOVE, dx, dy, 0)]);

  /// Mutlak koordinat 0..65535 birincil ekranı kaplar.
  @override
  void moveTo(double x, double y) => _mouse([
    (
      MOUSEEVENTF_MOVE | MOUSEEVENTF_ABSOLUTE,
      (x * 65535).round(),
      (y * 65535).round(),
      0,
    ),
  ]);

  @override
  void button(MouseButton button, {required bool down}) {
    final (d, u) = _flags(button);
    _mouse([(down ? d : u, 0, 0, 0)]);
  }

  @override
  void click(MouseButton button, int count) {
    final (d, u) = _flags(button);
    _mouse([
      for (var i = 0; i < count; i++) ...[(d, 0, 0, 0), (u, 0, 0, 0)],
    ]);
  }

  @override
  void wheel(int vertical, int horizontal) => _mouse([
    if (vertical != 0) (MOUSEEVENTF_WHEEL, 0, 0, vertical),
    if (horizontal != 0) (MOUSEEVENTF_HWHEEL, 0, 0, horizontal),
  ]);

  @override
  void type(String text) => _keys([
    // Unicode olayı klavye düzeninden bağımsız: ğ, ş, İ de doğru yazılır.
    for (final unit in text.codeUnits) ...[
      (VIRTUAL_KEY(0), unit, KEYEVENTF_UNICODE),
      (VIRTUAL_KEY(0), unit, KEYEVENTF_UNICODE | KEYEVENTF_KEYUP),
    ],
  ]);

  @override
  void press(String key, Set<Modifier> mods) {
    final vk = _vk(key);
    if (vk == null) return;
    final ext = _extended.contains(key)
        ? KEYEVENTF_EXTENDEDKEY
        : KEYBD_EVENT_FLAGS(0);
    final held = [
      for (final m in Modifier.values)
        if (mods.contains(m)) _modVk(m),
    ];
    _keys([
      for (final m in held) (m, 0, KEYBD_EVENT_FLAGS(0)),
      (vk, 0, ext),
      (vk, 0, ext | KEYEVENTF_KEYUP),
      for (final m in held.reversed) (m, 0, KEYEVENTF_KEYUP),
    ]);
  }

  static (MOUSE_EVENT_FLAGS, MOUSE_EVENT_FLAGS) _flags(MouseButton b) =>
      switch (b) {
        MouseButton.left => (MOUSEEVENTF_LEFTDOWN, MOUSEEVENTF_LEFTUP),
        MouseButton.right => (MOUSEEVENTF_RIGHTDOWN, MOUSEEVENTF_RIGHTUP),
        MouseButton.middle => (MOUSEEVENTF_MIDDLEDOWN, MOUSEEVENTF_MIDDLEUP),
      };

  static VIRTUAL_KEY _modVk(Modifier m) => switch (m) {
    Modifier.ctrl => VK_CONTROL,
    Modifier.alt => VK_MENU,
    Modifier.shift => VK_SHIFT,
    Modifier.win => VK_LWIN,
  };

  static const _extended = {
    Keys.left, Keys.right, Keys.up, Keys.down, Keys.home, Keys.end, //
    Keys.pageUp, Keys.pageDown, Keys.delete, Keys.win,
  };

  static VIRTUAL_KEY? _vk(String key) {
    if (key.length == 1) {
      // A-Z ve 0-9 sanal tuş kodları ASCII büyük harfle aynı.
      return VIRTUAL_KEY(key.toUpperCase().codeUnitAt(0));
    }
    return switch (key) {
      Keys.enter => VK_RETURN,
      Keys.backspace => VK_BACK,
      Keys.tab => VK_TAB,
      Keys.escape => VK_ESCAPE,
      Keys.space => VK_SPACE,
      Keys.delete => VK_DELETE,
      Keys.left => VK_LEFT,
      Keys.right => VK_RIGHT,
      Keys.up => VK_UP,
      Keys.down => VK_DOWN,
      Keys.home => VK_HOME,
      Keys.end => VK_END,
      Keys.pageUp => VK_PRIOR,
      Keys.pageDown => VK_NEXT,
      Keys.f5 => VK_F5,
      Keys.win => VK_LWIN,
      Keys.volumeUp => VK_VOLUME_UP,
      Keys.volumeDown => VK_VOLUME_DOWN,
      Keys.mute => VK_VOLUME_MUTE,
      Keys.playPause => VK_MEDIA_PLAY_PAUSE,
      Keys.nextTrack => VK_MEDIA_NEXT_TRACK,
      Keys.prevTrack => VK_MEDIA_PREV_TRACK,
      _ => null,
    };
  }

  void _mouse(List<(MOUSE_EVENT_FLAGS, int, int, int)> events) {
    if (events.isEmpty) return;
    final p = calloc<INPUT>(events.length);
    try {
      for (var i = 0; i < events.length; i++) {
        final (flags, dx, dy, data) = events[i];
        final e = p[i];
        e.type = INPUT_MOUSE;
        e.mi.dx = dx;
        e.mi.dy = dy;
        e.mi.mouseData = data;
        e.mi.dwFlags = flags;
      }
      SendInput(events.length, p, sizeOf<INPUT>());
    } finally {
      calloc.free(p);
    }
  }

  void _keys(List<(VIRTUAL_KEY, int, KEYBD_EVENT_FLAGS)> events) {
    if (events.isEmpty) return;
    final p = calloc<INPUT>(events.length);
    try {
      for (var i = 0; i < events.length; i++) {
        final (vk, scan, flags) = events[i];
        final e = p[i];
        e.type = INPUT_KEYBOARD;
        e.ki.wVk = vk;
        e.ki.wScan = scan;
        e.ki.dwFlags = flags;
      }
      SendInput(events.length, p, sizeOf<INPUT>());
    } finally {
      calloc.free(p);
    }
  }
}
