import 'dart:convert';
import 'dart:typed_data';

import 'keys.dart';

export 'keys.dart';

/// El sıkışmadan sonra şifreli kanaldan giden mesajlar.
sealed class Packet {
  const Packet();

  String get type;
  Map<String, Object?> get body => const {};

  /// 't' türe ayrılmıştır; gövdede kullanılmaz.
  Map<String, Object?> toJson() => {...body, 't': type};

  /// Şifrelenecek baytlar. JSON '{' ile başlar; dosya parçası 0 baytıyla.
  List<int> encode() => utf8.encode(jsonEncode(toJson()));

  static Packet decode(List<int> bytes) {
    if (bytes.isNotEmpty && bytes[0] == FileChunk.marker) {
      return FileChunk.decode(bytes);
    }
    if (bytes.isNotEmpty && bytes[0] == ScreenFrame.marker) {
      return ScreenFrame.decode(bytes);
    }
    final m = jsonDecode(utf8.decode(bytes));
    if (m is! Map<String, Object?>) throw const FormatException('Paket değil');
    return fromJson(m);
  }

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
      'fo' => FileOffer(i('id'), name: s('n') ?? '', size: i('sz')),
      'fe' => FileEnd(i('id')),
      'fk' => FileAck(i('id'), bytes: i('b'), done: m['d'] == true),
      'fx' => FileCancel(i('id'), reason: s('r')),
      'np' => NotificationPosted(
        key: s('k') ?? '',
        app: s('app') ?? '',
        package: s('pkg') ?? '',
        title: s('ti') ?? '',
        text: s('x') ?? '',
        at: i('at'),
        icon: s('ic'),
      ),
      'nr' => NotificationRemoved(s('k') ?? ''),
      'nd' => NotificationDismiss(s('k') ?? ''),
      'pm' => PhoneMedia(
        app: s('app'),
        title: s('ti'),
        artist: s('a'),
        playing: m['p'] == true,
      ),
      'pmc' => PhoneMediaCommand(s('a') ?? ''),
      'mt' => PointerTo(d('x'), d('y')),
      'ss' => ScreenStart(maxWidth: i('w'), quality: i('q')),
      'sx' => ScreenStop(reason: s('r')),
      'sa' => ScreenAck(i('n')),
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

/// Dosya gönderimi başlıyor; ardından [FileChunk]'lar ve [FileEnd] gelir.
class FileOffer extends Packet {
  const FileOffer(this.id, {required this.name, required this.size});
  final int id;
  final String name;
  final int size;
  @override
  String get type => 'fo';
  @override
  Map<String, Object?> get body => {'id': id, 'n': name, 'sz': size};
}

/// Dosyanın bir parçası. JSON yerine ikili gider: 0, 4 bayt kimlik, veri.
class FileChunk extends Packet {
  const FileChunk(this.id, this.data);
  final int id;
  final Uint8List data;

  static const marker = 0;

  @override
  String get type => 'fc';

  @override
  List<int> encode() {
    final out = Uint8List(5 + data.length);
    out[0] = marker;
    ByteData.sublistView(out).setUint32(1, id);
    out.setRange(5, out.length, data);
    return out;
  }

  static FileChunk decode(List<int> bytes) {
    final b = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
    if (b.length < 5) throw const FormatException('Kısa parça');
    return FileChunk(
      ByteData.sublistView(b).getUint32(1),
      Uint8List.sublistView(b, 5),
    );
  }
}

class FileEnd extends Packet {
  const FileEnd(this.id);
  final int id;
  @override
  String get type => 'fe';
  @override
  Map<String, Object?> get body => {'id': id};
}

/// Alıcının onayı: [bytes] o ana kadar yazılan; [done] dosya kaydedildi.
class FileAck extends Packet {
  const FileAck(this.id, {required this.bytes, this.done = false});
  final int id;
  final int bytes;
  final bool done;
  @override
  String get type => 'fk';
  @override
  Map<String, Object?> get body => {'id': id, 'b': bytes, 'd': done};
}

/// İki taraf da aktarımı durdurabilir.
class FileCancel extends Packet {
  const FileCancel(this.id, {this.reason});
  final int id;
  final String? reason;
  @override
  String get type => 'fx';
  @override
  Map<String, Object?> get body => {'id': id, 'r': ?reason};
}

/// Telefonda yeni bildirim. [icon] uygulama simgesi (PNG, base64); bir
/// oturumda her uygulama için yalnız ilk bildirimde gelir.
class NotificationPosted extends Packet {
  const NotificationPosted({
    required this.key,
    required this.app,
    required this.package,
    required this.title,
    required this.text,
    required this.at,
    this.icon,
  });
  final String key;
  final String app;
  final String package;
  final String title;
  final String text;
  final int at;
  final String? icon;
  @override
  String get type => 'np';
  @override
  Map<String, Object?> get body => {
    'k': key,
    'app': app,
    'pkg': package,
    'ti': title,
    'x': text,
    'at': at,
    'ic': ?icon,
  };
}

/// Bildirim telefonda kapandı.
class NotificationRemoved extends Packet {
  const NotificationRemoved(this.key);
  final String key;
  @override
  String get type => 'nr';
  @override
  Map<String, Object?> get body => {'k': key};
}

/// Bilgisayarda kapatılan bildirim telefondan da silinsin.
class NotificationDismiss extends Packet {
  const NotificationDismiss(this.key);
  final String key;
  @override
  String get type => 'nd';
  @override
  Map<String, Object?> get body => {'k': key};
}

/// Telefonda çalan medya; [title] null ise çalan bir şey yok.
class PhoneMedia extends Packet {
  const PhoneMedia({this.app, this.title, this.artist, this.playing = false});
  final String? app;
  final String? title;
  final String? artist;
  final bool playing;
  @override
  String get type => 'pm';
  @override
  Map<String, Object?> get body => {
    'app': ?app,
    'ti': ?title,
    'a': ?artist,
    'p': playing,
  };
}

/// Bilgisayardan telefondaki medyaya komut.
class PhoneMediaCommand extends Packet {
  const PhoneMediaCommand(this.action);
  final String action;

  static const toggle = 'toggle';
  static const next = 'next';
  static const previous = 'prev';
  static const actions = {toggle, next, previous};

  @override
  String get type => 'pmc';
  @override
  Map<String, Object?> get body => {'a': action};
}

double _round(double v) => (v * 100).roundToDouble() / 100;

/// Bu sürümün tanımadığı mesaj (yeni sürümden gelmiş olabilir); yok sayılır.
/// İmleci ekranda bir noktaya götürür: 0..1 arası, birincil ekrana göre
/// (ekran yansıtmada dokunulan yer).
class PointerTo extends Packet {
  const PointerTo(this.x, this.y);
  final double x;
  final double y;
  @override
  String get type => 'mt';
  @override
  Map<String, Object?> get body => {
    'x': (x * 1e5).round() / 1e5,
    'y': (y * 1e5).round() / 1e5,
  };
}

/// Telefon ekran görüntüsü ister: en çok [maxWidth] piksel genişlik, JPEG
/// kalitesi [quality].
class ScreenStart extends Packet {
  const ScreenStart({required this.maxWidth, required this.quality});
  final int maxWidth;
  final int quality;
  @override
  String get type => 'ss';
  @override
  Map<String, Object?> get body => {'w': maxWidth, 'q': quality};
}

/// İki yönde: telefon bıraktı ya da bilgisayar durdurdu / reddetti.
class ScreenStop extends Packet {
  const ScreenStop({this.reason});
  final String? reason;
  @override
  String get type => 'sx';
  @override
  Map<String, Object?> get body => {'r': ?reason};
}

/// Telefon kareyi aldı: bilgisayar bir sonrakini yollayabilir (akış
/// denetimi; yavaş ağda kareler birikmez).
class ScreenAck extends Packet {
  const ScreenAck(this.seq);
  final int seq;
  @override
  String get type => 'sa';
  @override
  Map<String, Object?> get body => {'n': seq};
}

/// Ekran karesi (JPEG). İkili: [1][sıra u32][ekran gen. u16][ekran yük. u16]
/// [jpeg]. Ekran boyutu bilgisayarın fiziksel çözünürlüğü.
class ScreenFrame extends Packet {
  const ScreenFrame(this.seq, this.screenWidth, this.screenHeight, this.jpeg);
  final int seq;
  final int screenWidth;
  final int screenHeight;
  final Uint8List jpeg;

  static const marker = 1;

  @override
  String get type => 'sf';

  @override
  List<int> encode() {
    final out = Uint8List(9 + jpeg.length);
    ByteData.sublistView(out)
      ..setUint8(0, marker)
      ..setUint32(1, seq)
      ..setUint16(5, screenWidth)
      ..setUint16(7, screenHeight);
    out.setRange(9, out.length, jpeg);
    return out;
  }

  static ScreenFrame decode(List<int> bytes) {
    final b = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
    if (b.length < 9) throw const FormatException('Kısa kare');
    final v = ByteData.sublistView(b);
    return ScreenFrame(
      v.getUint32(1),
      v.getUint16(5),
      v.getUint16(7),
      Uint8List.sublistView(b, 9),
    );
  }
}

class UnknownPacket extends Packet {
  const UnknownPacket(this.raw);
  final Map<String, Object?> raw;
  @override
  String get type => raw['t'] as String? ?? '?';
}
