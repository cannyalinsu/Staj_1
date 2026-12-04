import 'keys.dart';

export 'keys.dart';

/// El sıkışmadan sonra şifreli kanaldan giden mesajlar.
sealed class Packet {
  const Packet();

  String get type;
  Map<String, Object?> get body => const {};

  Map<String, Object?> toJson() => {'t': type, ...body};

  static Packet fromJson(Map<String, Object?> m) {
    int i(String k) => (m[k] as num?)?.toInt() ?? 0;
    double d(String k) => (m[k] as num?)?.toDouble() ?? 0;
    String? s(String k) => m[k] as String?;
    MouseButton b() => MouseButton.parse(s('b'));
    return switch (m['t']) {
      'ping' => Ping(i('at')),
      'pong' => Pong(i('at')),
      'pair' => PairRequest(token: s('token'), code: s('code')),
      'paired' => PairResult(ok: m['ok'] == true, reason: s('reason')),
      'mv' => PointerMove(d('x'), d('y')),
      'btn' => ButtonState(b(), down: m['d'] == true),
      'clk' => Click(b(), count: i('n').clamp(1, 3)),
      'scr' => Scroll(d('x'), d('y')),
      'txt' => TypeText(s('s') ?? ''),
      'key' => KeyPress(
        s('k') ?? '',
        mods: {
          for (final n in (m['m'] as List? ?? const [])) ?Modifier.parse('$n'),
        },
      ),
      'clip' => ClipboardUpdate(s('s') ?? ''),
      _ => UnknownPacket(m),
    };
  }
}

/// Gecikme ölçümü: karşı taraf aynı zamanı [Pong] ile geri yollar.
class Ping extends Packet {
  const Ping(this.at);
  final int at;
  @override
  String get type => 'ping';
  @override
  Map<String, Object?> get body => {'at': at};
}

class Pong extends Packet {
  const Pong(this.at);
  final int at;
  @override
  String get type => 'pong';
  @override
  Map<String, Object?> get body => {'at': at};
}

/// Telefonun ilk mesajı. Tanınan cihaz ikisini de boş yollar.
/// [token] QR'dan gelen uzun gizli değer; [code] elle girilen 6 hane.
class PairRequest extends Packet {
  const PairRequest({this.token, this.code});
  final String? token;
  final String? code;
  @override
  String get type => 'pair';
  @override
  Map<String, Object?> get body => {'token': ?token, 'code': ?code};
}

class PairResult extends Packet {
  const PairResult({required this.ok, this.reason});
  final bool ok;
  final String? reason;
  @override
  String get type => 'paired';
  @override
  Map<String, Object?> get body => {'ok': ok, 'reason': ?reason};
}

/// Touchpad'de parmak hareketi (mantıksal piksel, hız çarpanı uygulanmış).
class PointerMove extends Packet {
  const PointerMove(this.dx, this.dy);
  final double dx;
  final double dy;
  @override
  String get type => 'mv';
  @override
  Map<String, Object?> get body => {'x': _round(dx), 'y': _round(dy)};
}

/// Sürükleme için tuşu basılı tut / bırak.
class ButtonState extends Packet {
  const ButtonState(this.button, {required this.down});
  final MouseButton button;
  final bool down;
  @override
  String get type => 'btn';
  @override
  Map<String, Object?> get body => {'b': button.code, 'd': down};
}

class Click extends Packet {
  const Click(this.button, {this.count = 1});
  final MouseButton button;
  final int count;
  @override
  String get type => 'clk';
  @override
  Map<String, Object?> get body => {'b': button.code, 'n': count};
}

/// İki parmakla kaydırma; yön telefonda ayarlanmış olarak gelir
/// (pozitif y = sayfa aşağı).
class Scroll extends Packet {
  const Scroll(this.dx, this.dy);
  final double dx;
  final double dy;
  @override
  String get type => 'scr';
  @override
  Map<String, Object?> get body => {'x': _round(dx), 'y': _round(dy)};
}

/// Yazılan metin (Türkçe karakterler dahil, klavye düzeninden bağımsız).
class TypeText extends Packet {
  const TypeText(this.text);
  final String text;
  @override
  String get type => 'txt';
  @override
  Map<String, Object?> get body => {'s': text};
}

/// Tek tuş ya da kısayol. [key], [Keys] adlarından biri ya da tek harf/rakam.
class KeyPress extends Packet {
  const KeyPress(this.key, {this.mods = const {}});
  final String key;
  final Set<Modifier> mods;
  @override
  String get type => 'key';
  @override
  Map<String, Object?> get body => {
    'k': key,
    if (mods.isNotEmpty) 'm': [for (final m in mods) m.name],
  };
}

/// Pano içeriği (yalnız metin). İki yöne de gider.
class ClipboardUpdate extends Packet {
  const ClipboardUpdate(this.text);
  final String text;

  /// Bundan uzun metin eşitlenmez (kazara kopyalanan dev içerik).
  static const maxLength = 100000;

  @override
  String get type => 'clip';
  @override
  Map<String, Object?> get body => {'s': text};
}

double _round(double v) => (v * 100).roundToDouble() / 100;

/// Bu sürümün tanımadığı mesaj (yeni sürümden gelmiş olabilir); yok sayılır.
class UnknownPacket extends Packet {
  const UnknownPacket(this.raw);
  final Map<String, Object?> raw;
  @override
  String get type => raw['t'] as String? ?? '?';
}
