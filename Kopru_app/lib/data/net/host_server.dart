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

/// Eşleşme penceresinin gizli değerleri. Pencere her açıldığında
/// yenilenir; pencere kapalıyken hiçbiri geçmez.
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

  /// Yeni telefon eşleşirken (QR ya da kod) kullanıcıya sorulur: telefonun
  /// adı ve iki ekranda aynı görünmesi gereken doğrulama kodu.
  final Future<bool> Function(String deviceName, String verification) confirm;
  final int port;

  /// Bu kadar yanlış denemede eşleşme penceresi kapanır; yeniden açmak
  /// bilgisayardaki kullanıcının işidir (kaba kuvvetle kod denenemez).
  static const maxWrong = 5;

  /// "Telefon ekle" penceresinin süresi.
  static const pairingWindow = Duration(minutes: 2);

  /// El sıkışmasını bitirmemiş bağlantı sınırı (servis dışı bırakmaya karşı).
  static const _maxPending = 6;

  HttpServer? _server;
  PairingSecret _secret = PairingSecret.random();
  var _pairingOpen = false;
  DateTime? _pairingUntil;
  Timer? _pairingTimer;
  var _pending = 0;
  final _sessions = StreamController<HostSession>.broadcast();
  final _secretChanges = StreamController<PairingSecret>.broadcast();

  Stream<HostSession> get sessions => _sessions.stream;

  /// Eşleşme penceresi açıldı, kapandı ya da kod yenilendi.
  Stream<PairingSecret> get secretChanges => _secretChanges.stream;
  PairingSecret get secret => _secret;

  /// QR ve kod yalnız bu açıkken geçer.
  bool get pairingOpen => _pairingOpen;

  /// Pencerenin kapanacağı an; süresizse null.
  DateTime? get pairingUntil => _pairingOpen ? _pairingUntil : null;

  /// Gerçekte dinlenen port (testlerde 0 verilip sistem seçer).
  int get boundPort => _server?.port ?? port;

  /// Yeni QR ve kodla eşleşme penceresini açar. [duration] null ise
  /// kapatılana dek açık kalır (komut satırı sunucusu).
  void openPairing({Duration? duration = pairingWindow}) {
    _pairingTimer?.cancel();
    _secret = PairingSecret.random();
    _pairingOpen = true;
    _pairingUntil = duration == null ? null : DateTime.now().add(duration);
    if (duration != null) _pairingTimer = Timer(duration, closePairing);
    _secretChanges.add(_secret);
  }

  void closePairing() {
    _pairingTimer?.cancel();
    _pairingTimer = null;
    if (!_pairingOpen) return;
    _pairingOpen = false;
    // Eski QR ve kod artık işe yaramasın.
    _secret = PairingSecret.random();
    _secretChanges.add(_secret);
  }

  /// Açıksa QR ve kodu yeniler (ör. ekran başkasına göründüyse).
  void renewSecret() {
    if (_pairingOpen) {
      openPairing(duration: _pairingUntil == null ? null : pairingWindow);
    }
  }

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.anyIPv4, port);
    _server!.listen((req) async {
      Future<void> refuse(int code) async {
        req.response.statusCode = code;
        await req.response.close();
      }

      if (!WebSocketTransformer.isUpgradeRequest(req)) {
        return refuse(HttpStatus.notFound);
      }
      final from = req.connectionInfo?.remoteAddress;
      // Yalnız yerel ağ. Tarayıcılar her zaman Origin yollar, Köprü
      // yollamaz: kötü niyetli bir web sayfası bağlantı açamaz.
      if (from == null || !isPrivateAddress(from)) {
        return refuse(HttpStatus.forbidden);
      }
      if (req.headers.value('origin') != null) {
        return refuse(HttpStatus.forbidden);
      }
      if (_pending >= _maxPending) {
        return refuse(HttpStatus.serviceUnavailable);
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
        advertiseName: () => _pairingOpen,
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
    _pairingTimer?.cancel();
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
    _pending++;
    var counted = true;
    void settle() {
      if (counted) _pending--;
      counted = false;
    }

    final SecureChannel ch;
    try {
      ch = await SecureChannel.accept(ws, identity);
    } on HandshakeException {
      settle();
      return;
    }
    try {
      final first = await ch.packets.first.timeout(const Duration(seconds: 10));
      settle();
      if (first is! PairRequest) throw const HandshakeException('Beklenmeyen');
      final peer = ch.peer;
      final known = await devices.find(peer.id);
      final secret = _secret;

      bool ok;
      String? reason;
      final guessed = first.code != null || first.token != null;
      final matches =
          _pairingOpen &&
          ((first.token != null && _eq(first.token!, secret.token)) ||
              (first.code != null && _eq(first.code!, secret.code)));
      if (known != null && sameBytes(known.publicKey, peer.publicKey)) {
        ok = true;
      } else if (matches) {
        // QR'ı ekranda gören biri de sessizce eşleşemesin: her yeni telefon
        // bilgisayarda onaylanır.
        ok = await confirm(peer.name, ch.verification);
        if (ok) closePairing();
        reason = ok ? null : 'Bilgisayarda reddedildi';
      } else {
        ok = false;
        reason = known != null
            ? 'Cihaz kimliği değişmiş, yeniden eşleştirin'
            : !guessed
            ? 'Bu bilgisayar telefonu tanımıyor, yeniden eşleştirin'
            : !_pairingOpen
            ? 'Bilgisayarda "Telefon ekle"ye basıp yeni kodu kullanın'
            : 'Eşleşme kodu geçersiz';
        // Yalnız açık penceredeki kod/QR denemesi sayılır.
        if (guessed && _pairingOpen && ++secret.wrongAttempts >= maxWrong) {
          closePairing();
          reason =
              'Çok fazla yanlış deneme. Bilgisayarda yeniden '
              '"Telefon ekle"ye basın.';
        }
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
      settle();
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
