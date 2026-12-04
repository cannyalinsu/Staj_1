import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../crypto/identity.dart';

/// Ağda bulunan bir Köprü bilgisayarı. Kimliği yalnız ipucudur: bağlanınca
/// açık anahtar yine doğrulanır.
class FoundHost {
  const FoundHost({
    required this.id,
    required this.name,
    required this.address,
    required this.port,
  });
  final String id;
  final String name;
  final String address;
  final int port;
}

/// Yerel ağda UDP yayınıyla bulma: telefon "KOPRU1?" yayınlar, açık olan
/// bilgisayarlar adını, kimliğini ve portunu döner.
class Discovery {
  const Discovery({this.port = defaultPort});

  static const defaultPort = 47821;
  static final _ask = utf8.encode('KOPRU1?');

  final int port;

  /// [timeout] boyunca gelen yanıtlar (aynı bilgisayar bir kez).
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
      if (h != null) found[h.id] = h;
    });
    final to = targets ?? [InternetAddress('255.255.255.255')];
    // UDP kaybolabilir: iki kez sor.
    for (var i = 0; i < 2; i++) {
      for (final t in to) {
        try {
          socket.send(_ask, t, port);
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
      if (m is! Map || m['k'] != 'kopru') return null;
      return FoundHost(
        id: m['id'] as String,
        name: m['n'] as String,
        address: d.address.address,
        port: (m['p'] as num).toInt(),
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
    this.port = Discovery.defaultPort,
  });

  final Identity identity;
  final int servicePort;
  final int port;
  RawDatagramSocket? _socket;

  Future<void> start() async {
    final s = _socket = await RawDatagramSocket.bind(
      InternetAddress.anyIPv4,
      port,
    );
    final reply = utf8.encode(
      jsonEncode({
        'k': 'kopru',
        'v': 1,
        'id': identity.id,
        'n': identity.name,
        'p': servicePort,
      }),
    );
    s.listen((e) {
      if (e != RawSocketEvent.read) return;
      final d = s.receive();
      if (d == null || utf8.decode(d.data, allowMalformed: true) != 'KOPRU1?') {
        return;
      }
      s.send(reply, d.address, d.port);
    });
  }

  int? get boundPort => _socket?.port;

  void stop() {
    _socket?.close();
    _socket = null;
  }
}
