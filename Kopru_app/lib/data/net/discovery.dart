import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../crypto/identity.dart';
import 'secure_channel.dart';

/// Yerel ağ adresi mi: geri döngü, 10/8, 172.16/12, 192.168/16,
/// 169.254/16 ve 100.64/10 (operatör NAT'ı, Tailscale). İnternetten gelen
/// istekler reddedilir.
bool isPrivateAddress(InternetAddress a) {
  if (a.isLoopback || a.isLinkLocal) return true;
  if (a.type != InternetAddressType.IPv4) return false;
  final b = a.rawAddress;
  return b[0] == 10 ||
      (b[0] == 172 && b[1] >= 16 && b[1] <= 31) ||
      (b[0] == 192 && b[1] == 168) ||
      (b[0] == 100 && b[1] >= 64 && b[1] <= 127);
}

final _hmac = Hmac.sha256();

/// Yanıttaki etiket: bilgisayarın açık anahtarıyla rastgele sayının
/// HMAC'i. Anahtarı bilen (eşleşmiş) telefon bilgisayarını tanır; ağdaki
/// başkaları sabit bir kimlik görüp cihazı ağdan ağa izleyemez.
Future<List<int>> _tag(List<int> publicKey, List<int> nonce) async {
  final mac = await _hmac.calculateMac(nonce, secretKey: SecretKey(publicKey));
  return mac.bytes.sublist(0, 16);
}

/// Ağda bulunan bir Köprü bilgisayarı. Yalnız ipucudur: bağlanınca açık
/// anahtar yine doğrulanır.
class FoundHost {
  const FoundHost({
    required this.address,
    required this.port,
    required this.nonce,
    required this.tag,
    this.name,
  });

  final String address;
  final int port;

  /// Yalnız bilgisayarda "Telefon ekle" açıkken gelir.
  final String? name;
  final List<int> nonce;
  final List<int> tag;

  /// Bu yanıt açık anahtarı [publicKey] olan bilgisayardan mı?
  Future<bool> isHost(List<int> publicKey) async =>
      sameBytes(await _tag(publicKey, nonce), tag);
}

/// Yerel ağda UDP yayınıyla bulma: telefon soru yayınlar, açık olan
/// bilgisayarlar portunu (eşleşme açıksa adını da) döner.
class Discovery {
  const Discovery({this.port = defaultPort});

  static const defaultPort = 47821;

  /// Soru en az yanıt kadar büyük: sahte kaynak adresli sorularla başka
  /// birine büyütülmüş trafik yansıtılamaz.
  static const querySize = 512;
  static final query = Uint8List(querySize)..setAll(0, utf8.encode('KOPRU2?'));

  final int port;

  /// [timeout] boyunca gelen yanıtlar (aynı adres bir kez).
  /// [targets] verilmezse yerel ağa yayın yapılır.
  Future<List<FoundHost>> scan({
    Duration timeout = const Duration(milliseconds: 1200),
    List<InternetAddress>? targets,
  }) async {
    final RawDatagramSocket socket;
    try {
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    } on SocketException {
      return const [];
    }
    socket.broadcastEnabled = true;
    final found = <String, FoundHost>{};
    final sub = socket.listen((e) {
      if (e != RawSocketEvent.read) return;
      final d = socket.receive();
      if (d == null) return;
      final h = _parse(d);
      if (h != null) found['${h.address}:${h.port}'] = h;
    });
    final to = targets ?? [InternetAddress('255.255.255.255')];
    // UDP kaybolabilir: iki kez sor.
    for (var i = 0; i < 2; i++) {
      for (final t in to) {
        try {
          socket.send(query, t, port);
        } on SocketException {
          // Ağ yok: boş liste döner.
        }
      }
      await Future<void>.delayed(timeout ~/ 2);
    }
    await sub.cancel();
    socket.close();
    return found.values.toList();
  }

  static FoundHost? _parse(Datagram d) {
    try {
      final m = jsonDecode(utf8.decode(d.data));
      if (m is! Map || m['k'] != 'kopru' || m['v'] != 2) return null;
      final name = m['n'];
      return FoundHost(
        address: d.address.address,
        port: (m['p'] as num).toInt(),
        nonce: base64Decode(m['r'] as String),
        tag: base64Decode(m['h'] as String),
        name: name is String && name.isNotEmpty ? name : null,
      );
    } on Object {
      return null;
    }
  }
}

/// Bilgisayar tarafı: bulma sorularına yanıt verir.
class DiscoveryResponder {
  DiscoveryResponder({
    required this.identity,
    required this.servicePort,
    required this.advertiseName,
    this.port = Discovery.defaultPort,
  });

  final Identity identity;
  final int servicePort;
  final int port;

  /// true iken yanıtta bilgisayarın adı da gider (eşleşme penceresi açık).
  final bool Function() advertiseName;

  RawDatagramSocket? _socket;
  final _random = Random.secure();

  /// Kaynak başına son yanıt zamanı: aynı adrese saniyede en çok birkaç
  /// yanıt.
  final _last = <String, DateTime>{};

  Future<void> start() async {
    final s = _socket = await RawDatagramSocket.bind(
      InternetAddress.anyIPv4,
      port,
    );
    final ask = utf8.encode('KOPRU2?');
    s.listen((e) {
      if (e != RawSocketEvent.read) return;
      final d = s.receive();
      if (d == null) return;
      if (d.data.length < Discovery.querySize) return;
      for (var i = 0; i < ask.length; i++) {
        if (d.data[i] != ask[i]) return;
      }
      if (!isPrivateAddress(d.address) || _tooSoon(d.address.address)) return;
      _reply(s, d.address, d.port);
    });
  }

  bool _tooSoon(String from) {
    final now = DateTime.now();
    final last = _last[from];
    if (last != null && now.difference(last).inMilliseconds < 250) {
      return true;
    }
    if (_last.length > 256) _last.clear();
    _last[from] = now;
    return false;
  }

  Future<void> _reply(RawDatagramSocket s, InternetAddress to, int p) async {
    final nonce = List.generate(16, (_) => _random.nextInt(256));
    final tag = await _tag(identity.publicKey, nonce);
    final reply = utf8.encode(
      jsonEncode({
        'k': 'kopru',
        'v': 2,
        'p': servicePort,
        'r': base64Encode(nonce),
        'h': base64Encode(tag),
        if (advertiseName()) 'n': identity.name,
      }),
    );
    if (_socket == s) s.send(reply, to, p);
  }

  int? get boundPort => _socket?.port;

  void stop() {
    _socket?.close();
    _socket = null;
  }
}
