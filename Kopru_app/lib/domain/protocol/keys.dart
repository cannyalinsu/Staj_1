enum MouseButton {
  left('l'),
  right('r'),
  middle('m');

  const MouseButton(this.code);
  final String code;

  static MouseButton parse(String? code) =>
      values.firstWhere((b) => b.code == code, orElse: () => left);
}

enum Modifier {
  ctrl,
  alt,
  shift,
  win;

  static Modifier? parse(String name) {
    for (final m in values) {
      if (m.name == name) return m;
    }
    return null;
  }
}

/// Telefonun basabildiği adlı tuşlar. Bunlara ek olarak tek harf (a-z) ve
/// rakam (0-9) da geçerli.
abstract final class Keys {
  static const enter = 'enter';
  static const backspace = 'backspace';
  static const tab = 'tab';
  static const escape = 'escape';
  static const space = 'space';
  static const delete = 'delete';
  static const left = 'left';
  static const right = 'right';
  static const up = 'up';
  static const down = 'down';
  static const home = 'home';
  static const end = 'end';
  static const pageUp = 'pageUp';
  static const pageDown = 'pageDown';
  static const f5 = 'f5';
  static const win = 'win';
  static const volumeUp = 'volumeUp';
  static const volumeDown = 'volumeDown';
  static const mute = 'mute';
  static const playPause = 'playPause';
  static const nextTrack = 'nextTrack';
  static const prevTrack = 'prevTrack';

  static const named = {
    enter, backspace, tab, escape, space, delete, left, right, up, down, //
    home, end, pageUp, pageDown, f5, win, volumeUp, volumeDown, mute,
    playPause, nextTrack, prevTrack,
  };

  static final _single = RegExp(r'^[a-z0-9]$');

  static bool isValid(String key) =>
      named.contains(key) || _single.hasMatch(key);
}
