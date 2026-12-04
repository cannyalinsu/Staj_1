import 'dart:async';
import 'dart:io';
import 'dart:math';

import '../../domain/models/paired_device.dart';
import '../../domain/models/pairing_invite.dart';
import '../../domain/protocol/packet.dart';
import '../crypto/identity.dart';
import '../repositories/device_repository.dart';
import 'discovery.dart';
import 'secure_channel.dart';

/// Eşleşme penceresinin gizli değerleri. Başarılı eşleşmeden ya da çok
/// sayıda yanlış denemeden sonra yenilenir.
class PairingSecret {
  PairingSecret._(this.token, this.code);

  factory PairingSecret.random() {
    final r = Random.secure();
    const abc = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789';
    final token = List.generate(24, (_) => abc[r.nextInt(abc.length)]).join();
    final code = r.nextInt(1000000).toString().padLeft(6, '0');
    return PairingSecret._(token, code);
  }

  /// QR'daki uzun değer: bilen telefon ek onaysız eşleşir.
  final String token;

  /// Ekranda yazan 6 hane: elle girilir, ayrıca doğrulama kodu onayı ister.
  final String code;
  int wrongAttempts = 0;
}

/// Bağlı telefon.
class HostSession {
  HostSession(this.device, this.channel) {
    _sub = channel.packets.listen((p) {
      if (p is Ping) channel.send(Pong(p.at)).catchError((_) {});
    });
    channel.done.then((_) => _sub.cancel());
  }

  final PairedDevice device;
  final SecureChannel channel;
  late final StreamSubscription<Packet> _sub;
}

/// Bilgisayar tarafı: telefonların bağlandığı WebSocket sunucusu.
class HostServer {
  HostServer({
    required this.identity,
    required this.devices,
    required this.confirm,
    this.port = defaultPort,
    this.discoveryPort = Discovery.defaultPort,
  });

  final Identity identity;
  final DeviceRepository devices;

  /// Ağda bulma yanıtçısının portu; null ise kapalı.
  final int? discoveryPort;
  DiscoveryResponder? _responder;

  /// Elle kodla eşleşmede kullanıcıya sorulur: telefonun adı ve iki
  /// ekranda aynı görünmesi gereken doğrulama kodu.
  final Future<bool> Function(String deviceName, String verification) confirm;
  final int port;

  static const _maxWrong = 5;

  HttpServer? _server;
  PairingSecret _secret = PairingSecret.random();
  final _sessions = StreamController<HostSession>.broadcast();
  final _secretChanges = StreamController<PairingSecret>.broadcast();

  Stream<HostSession> get sessions => _sessions.stream;
  Stream<PairingSecret> get secretChanges => _secretChanges.stream;
  PairingSecret get secret => _secret;

  /// Gerçekte dinlenen port (testlerde 0 verilip sistem seçer).
  int get boundPort => _server?.port ?? port;

  void renewSecret() {
    _secret = PairingSecret.random();
    _secretChanges.add(_secret);
  }

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.anyIPv4, port);
    _server!.listen((req) async {
      if (!WebSocketTransformer.isUpgradeRequest(req)) {
        req.response.statusCode = HttpStatus.notFound;
        await req.response.close();
        return;
      }
      // Şifreli veri sıkışmaz; sıkıştırma yalnız işlemci yer.
      final ws = await WebSocketTransformer.upgrade(
        req,
        compression: CompressionOptions.compressionOff,
      );
      unawaited(_handle(ws));
    });
    final dp = discoveryPort;
    if (dp != null) {
      final r = DiscoveryResponder(
        identity: identity,
        servicePort: boundPort,
        port: dp,
      );
      try {
        await r.start();
        _responder = r;
      } on SocketException {
        // Port meşgul: elle adres ve QR yine çalışır.
      }
    }
  }

  /// Bulma yanıtçısının gerçek portu (testlerde 0 verilir).
  int? get boundDiscoveryPort => _responder?.boundPort;

  Future<void> stop() async {
    _responder?.stop();
    _responder = null;
    await _server?.close(force: true);
    _server = null;
  }

  /// QR'a konan davet; bilgisayarın yerel ağ adresleriyle.
  Future<PairingInvite> invite() async => PairingInvite(
    name: identity.name,
    addresses: await localAddresses(),
    port: boundPort,
    hostKey: identity.publicKey,
    token: _secret.token,
  );

  Future<void> _handle(WebSocket ws) async {
    final SecureChannel ch;
    try {
      ch = await SecureChannel.accept(ws, identity);
    } on HandshakeException {
      return;
    }
    try {
      final first = await ch.packets.first.timeout(const Duration(seconds: 10));
      if (first is! PairRequest) throw const HandshakeException('Beklenmeyen');
      final peer = ch.peer;
      final known = await devices.find(peer.id);
      final secret = _secret;

      bool ok;
      String? reason;
      if (known != null && sameBytes(known.publicKey, peer.publicKey)) {
        ok = true;
      } else if (first.token != null && _eq(first.token!, secret.token)) {
        ok = true;
        renewSecret();
      } else if (first.code != null && _eq(first.code!, secret.code)) {
        ok = await confirm(peer.name, ch.verification);
        if (ok) renewSecret();
        reason = ok ? null : 'Bilgisayarda reddedildi';
      } else {
        ok = false;
        final guessed = first.code != null || first.token != null;
        reason = known != null
            ? 'Cihaz kimliği değişmiş, yeniden eşleştirin'
            : guessed
            ? 'Eşleşme kodu geçersiz'
            : 'Bu bilgisayar telefonu tanımıyor, yeniden eşleştirin';
        // Yalnız kod ya da QR denemesi sayılır; unutulmuş telefonun kodsuz
        // yeniden bağlanması ekrandaki kodu yeniletmesin.
        if (guessed && ++secret.wrongAttempts >= _maxWrong) renewSecret();
      }

      if (!ok) {
        await ch.send(PairResult(ok: ok, reason: reason));
        await ch.close();
        return;
      }
      final device = PairedDevice(
        id: peer.id,
        name: peer.name,
        publicKey: peer.publicKey,
        lastSeen: DateTime.now(),
      );
      // Oturum, telefon cevabı alıp ilk paketini yollamadan dinlemeye başlar.
      final session = HostSession(device, ch);
      await ch.send(const PairResult(ok: true));
      await devices.save(device);
      _sessions.add(session);
    } on Object {
      await ch.close();
    }
  }

  static bool _eq(String a, String b) => sameBytes(a.codeUnits, b.codeUnits);

  /// Yerel ağdaki IPv4 adresleri; sanal adaptörler sona atılır.
  static Future<List<String>> localAddresses() async {
    final list = await NetworkInterface.list(type: InternetAddressType.IPv4);
    bool isVirtual(NetworkInterface i) {
      final n = i.name.toLowerCase();
      return n.contains('vethernet') ||
          n.contains('virtual') ||
          n.contains('vmware') ||
          n.contains('wsl') ||
          n.contains('loopback');
    }

    list.sort((a, b) => (isVirtual(a) ? 1 : 0) - (isVirtual(b) ? 1 : 0));
    return [
      for (final i in list)
        for (final a in i.addresses)
          if (!a.isLoopback && !a.isLinkLocal) a.address,
    ];
  }
}
