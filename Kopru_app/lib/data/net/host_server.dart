import 'dart:async';
import 'dart:io';
import 'dart:math';

import '../../domain/models/paired_device.dart';
import '../../domain/models/pairing_invite.dart';
import '../../domain/protocol/packet.dart';
import '../crypto/identity.dart';
import '../repositories/device_repository.dart';
import 'discovery.dart';
import 'frame_link.dart';
import 'relay.dart';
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
  HostSession(this.device, this.channel, {this.viaRelay = false}) {
    _sub = channel.packets.listen((p) {
      if (p is Ping) channel.send(Pong(p.at)).catchError((_) {});
    });
    channel.done.then((_) => _sub.cancel());
  }

  final PairedDevice device;
  final SecureChannel channel;

  /// Telefon internetteki aracı sunucu üstünden bağlı.
  final bool viaRelay;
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
      unawaited(_handle(WebSocketLink(ws)));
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
    stopRelay();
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

  // --- Uzaktan erişim (aracı sunucu) ---

  Relay? _relay;

  /// Her açılışta yenilenir: eski döngüler kendini bitirir.
  Object? _relayToken;
  StreamSubscription<List<PairedDevice>>? _relayDevices;

  /// Cihaz kimliği → aracıdaki bekleyen ya da süren bağlantı.
  final _relayLinks = <String, RelayLink?>{};

  bool get relayOn => _relay != null;

  /// Eşleşmiş her telefon için aracıdaki ortak odada bekler: telefon aynı
  /// ağda değilken oradan bağlanır. Yeni eşleşme buradan kabul edilmez.
  Future<void> startRelay(Relay relay) async {
    if (_relay == relay) return;
    stopRelay();
    _relay = relay;
    _relayToken = Object();
    _relayDevices = devices.changes.listen(_watchAll);
    _watchAll(await devices.all());
  }

  void stopRelay() {
    _relay = null;
    _relayToken = null;
    _relayDevices?.cancel();
    _relayDevices = null;
    final links = _relayLinks.values.toList();
    _relayLinks.clear();
    for (final l in links) {
      l?.close();
    }
  }

  void _watchAll(List<PairedDevice> list) {
    final r = _relay;
    final token = _relayToken;
    if (r == null || token == null) return;
    for (final d in list) {
      if (!_relayLinks.containsKey(d.id)) {
        unawaited(_relayLoop(token, r, d));
      }
    }
    // Silinen cihazın odası kapanır.
    final ids = {for (final d in list) d.id};
    for (final id in _relayLinks.keys.where((k) => !ids.contains(k)).toList()) {
      _relayLinks.remove(id)?.close();
    }
  }

  Future<void> _relayLoop(Object token, Relay r, PairedDevice d) async {
    _relayLinks[d.id] = null;
    bool live() => _relayToken == token && _relayLinks.containsKey(d.id);
    final room = await Relay.room(identity, d.publicKey);
    var wait = 2;
    while (live()) {
      try {
        final link = await r.join(room, 'host');
        if (!live()) {
          await link.close();
          return;
        }
        _relayLinks[d.id] = link;
        wait = 2;
        final ch = await _handle(link, onlyId: d.id);
        if (ch != null) await ch.done;
        await link.close();
        await Future<void>.delayed(const Duration(seconds: 1));
      } on RelayRefused catch (e) {
        // Kota dolduysa gün dönene dek seyrek dene; sunucuyu yorma.
        await Future<void>.delayed(
          e.quota ? const Duration(minutes: 30) : const Duration(minutes: 1),
        );
      } on Object {
        // Sunucuya ulaşılamadı ya da internet yok: artan aralıkla dene.
        await Future<void>.delayed(Duration(seconds: wait));
        wait = min(wait * 2, 300);
      }
    }
  }

  /// Bağlantıyı el sıkışma ve eşleşme kontrolünden geçirir; oturum
  /// başlarsa kanalını döner. [onlyId] verilirse (aracı odası) yalnız o
  /// eşleşmiş cihaz kabul edilir.
  Future<SecureChannel?> _handle(FrameLink ws, {String? onlyId}) async {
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
      return null;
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
          onlyId == null &&
          _pairingOpen &&
          ((first.token != null && _eq(first.token!, secret.token)) ||
              (first.code != null && _eq(first.code!, secret.code)));
      if (known != null && sameBytes(known.publicKey, peer.publicKey)) {
        ok = onlyId == null || onlyId == known.id;
        if (!ok) reason = 'Bu oda başka bir cihazın';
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
            : onlyId != null
            ? 'Yeni telefon yalnız aynı ağda eşleşir'
            : !guessed
            ? 'Bu bilgisayar telefonu tanımıyor, yeniden eşleştirin'
            : !_pairingOpen
            ? 'Bilgisayarda "Telefon ekle"ye basıp yeni kodu kullanın'
            : 'Eşleşme kodu geçersiz';
        // Yalnız açık penceredeki kod/QR denemesi sayılır.
        if (onlyId == null &&
            guessed &&
            _pairingOpen &&
            ++secret.wrongAttempts >= maxWrong) {
          closePairing();
          reason =
              'Çok fazla yanlış deneme. Bilgisayarda yeniden '
              '"Telefon ekle"ye basın.';
        }
      }

      if (!ok) {
        await ch.send(PairResult(ok: ok, reason: reason));
        await ch.close();
        return null;
      }
      final device = PairedDevice(
        id: peer.id,
        name: peer.name,
        publicKey: peer.publicKey,
        lastSeen: DateTime.now(),
      );
      // Oturum, telefon cevabı alıp ilk paketini yollamadan dinlemeye başlar.
      final session = HostSession(device, ch, viaRelay: onlyId != null);
      await ch.send(const PairResult(ok: true));
      await devices.save(device);
      _sessions.add(session);
      return ch;
    } on Object {
      settle();
      await ch.close();
      return null;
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
