import 'dart:async';
import 'dart:io';

import '../../domain/models/paired_device.dart';
import '../../domain/models/pairing_invite.dart';
import '../../domain/protocol/packet.dart';
import '../crypto/identity.dart';
import 'discovery.dart';
import 'frame_link.dart';
import 'relay.dart';
import 'secure_channel.dart';

class PairingFailure implements Exception {
  const PairingFailure(this.message, {this.retryable = false});
  final String message;

  /// Ağ sorunu: yeniden denemek işe yarayabilir. Değilse bilgisayar
  /// reddetmiştir ya da kimlik uyuşmamıştır.
  final bool retryable;
  @override
  String toString() => message;
}

/// Bilgisayara açılmış şifreli oturum.
class RemoteSession {
  RemoteSession(this.host, this.channel, {this.viaRelay = false});
  final PairedDevice host;
  final SecureChannel channel;

  /// Aynı ağda değil, internetteki aracı sunucu üstünden.
  final bool viaRelay;
}

/// Telefon tarafı: bilgisayara bağlanır ve eşleşir.
class RemoteClient {
  RemoteClient(
    this.identity, {
    this.discovery = const Discovery(),
    this.relay,
    this.relayWait = const Duration(seconds: 20),
  });

  final Identity identity;
  final Discovery discovery;

  /// Yerel ağda bulunamayan eşleşmiş bilgisayar için; null ise kullanılmaz.
  final Relay? relay;

  /// Aracı odasında bilgisayarın gelmesi için beklenen süre.
  final Duration relayWait;

  /// QR davetiyle eşleşme: bilgisayarın anahtarı davette yazılı. Yeni
  /// telefon bilgisayarda onaylanır; [onVerify] o sırada gösterilecek kodu
  /// verir.
  Future<RemoteSession> pairWithInvite(
    PairingInvite invite, {
    void Function(String verification)? onVerify,
  }) => _connect(
    addresses: invite.addresses,
    port: invite.port,
    expectedKey: invite.hostKey,
    request: PairRequest(token: invite.token),
    onVerify: onVerify,
    answerTimeout: const Duration(seconds: 90),
  );

  /// Elle adres + 6 hane. Bilgisayarın anahtarı bilinmediği için
  /// [onVerify] ile doğrulama kodu gösterilir; bilgisayar onaylayana kadar
  /// beklenir.
  Future<RemoteSession> pairWithCode({
    required String address,
    required String code,
    int port = defaultPort,
    required void Function(String verification) onVerify,
  }) => _connect(
    addresses: [address],
    port: port,
    request: PairRequest(code: code),
    onVerify: onVerify,
    answerTimeout: const Duration(seconds: 90),
  );

  /// Önceden eşleşmiş bilgisayara yeniden bağlanma.
  /// Bilinen adreslerle bağlanır; olmazsa ağda arar (bilgisayarın adresi
  /// değişmiş olabilir), o da olmazsa aracı sunucuyu dener. Her yolda
  /// bilgisayar aynı açık anahtarla doğrulanır.
  Future<RemoteSession> reconnect(
    PairedDevice host, {
    List<InternetAddress>? scanTargets,
  }) async {
    Future<RemoteSession> at(List<String> addresses, int port) => _connect(
      addresses: addresses,
      port: port,
      expectedKey: host.publicKey,
      request: const PairRequest(),
    );
    try {
      return await at(host.addresses, host.port ?? defaultPort);
    } on PairingFailure catch (e) {
      if (!e.retryable) rethrow;
      FoundHost? found;
      for (final f in await discovery.scan(targets: scanTargets)) {
        if (await f.isHost(host.publicKey)) {
          found = f;
          break;
        }
      }
      final hit = found;
      if (hit != null) {
        try {
          return await at([
            hit.address,
            ...host.addresses.where((a) => a != hit.address),
          ], hit.port);
        } on PairingFailure catch (e2) {
          if (!e2.retryable) rethrow;
        }
      }
      final r = relay;
      if (r == null) rethrow;
      return _viaRelay(r, host);
    }
  }

  Future<RemoteSession> _viaRelay(Relay r, PairedDevice host) async {
    final RelayLink link;
    try {
      link = await r.join(
        await Relay.room(identity, host.publicKey),
        'phone',
        wait: relayWait,
      );
    } on RelayRefused catch (e) {
      throw PairingFailure(
        e.quota
            ? 'Uzaktan erişimin günlük sınırı doldu. Aynı Wi-Fi ağında '
                  "bağlanabilirsin; sınır gece 03:00'te sıfırlanır."
            : 'Çok sık bağlanmaya çalışıldı. Biraz sonra yeniden dene.',
        retryable: !e.quota,
      );
    } on Object {
      throw const PairingFailure(
        'Bilgisayara ulaşılamadı. Açık olmalı; farklı ağdaysa bilgisayarda '
        'uzaktan erişim açık olmalı.',
        retryable: true,
      );
    }
    return _establish(
      link,
      request: const PairRequest(),
      expectedKey: host.publicKey,
      answerTimeout: const Duration(seconds: 15),
      makeHost: (_) => host.copyWith(lastSeen: DateTime.now()),
      viaRelay: true,
    );
  }

  Future<RemoteSession> _connect({
    required List<String> addresses,
    required int port,
    required PairRequest request,
    List<int>? expectedKey,
    void Function(String verification)? onVerify,
    Duration answerTimeout = const Duration(seconds: 10),
  }) async {
    final (ws, address) = await _open(addresses, port);
    return _establish(
      WebSocketLink(ws),
      request: request,
      expectedKey: expectedKey,
      onVerify: onVerify,
      answerTimeout: answerTimeout,
      makeHost: (peer) => PairedDevice(
        id: peer.id,
        name: peer.name,
        publicKey: peer.publicKey,
        lastSeen: DateTime.now(),
        // Çalışan adres başa: sonraki bağlantı önce onu dener.
        addresses: [address, ...addresses.where((a) => a != address)],
        port: port,
      ),
    );
  }

  Future<RemoteSession> _establish(
    FrameLink ws, {
    required PairRequest request,
    required PairedDevice Function(Peer peer) makeHost,
    List<int>? expectedKey,
    void Function(String verification)? onVerify,
    required Duration answerTimeout,
    bool viaRelay = false,
  }) async {
    final SecureChannel ch;
    try {
      ch = await SecureChannel.initiate(ws, identity);
    } on HandshakeException catch (e) {
      throw PairingFailure(e.message, retryable: true);
    }
    try {
      if (expectedKey != null && !sameBytes(expectedKey, ch.peer.publicKey)) {
        throw const PairingFailure(
          'Bilgisayarın kimliği uyuşmuyor. Araya giren bir cihaz olabilir.',
        );
      }
      onVerify?.call(ch.verification);
      final answer = ch.packets.first.timeout(answerTimeout);
      await ch.send(request);
      final result = await answer;
      if (result is! PairResult) {
        throw const PairingFailure('Beklenmeyen yanıt');
      }
      if (!result.ok) {
        throw PairingFailure(result.reason ?? 'Eşleşme reddedildi');
      }
      return RemoteSession(makeHost(ch.peer), ch, viaRelay: viaRelay);
    } on Object catch (e) {
      await ch.close();
      if (e is PairingFailure) rethrow;
      if (e is TimeoutException) {
        throw const PairingFailure('Yanıt gelmedi', retryable: true);
      }
      throw const PairingFailure('Bağlantı koptu', retryable: true);
    }
  }

  /// Adreslerin hepsine aynı anda bağlanmayı dener; ilk açılanı alır.
  static Future<(WebSocket, String)> _open(
    List<String> addresses,
    int port,
  ) async {
    if (addresses.isEmpty) throw const PairingFailure('Adres yok');
    const unreachable = PairingFailure(
      'Bilgisayara ulaşılamadı. Aynı Wi-Fi ağında olmalı ve Köprü açık '
      'olmalı.',
      retryable: true,
    );
    final done = Completer<(WebSocket, String)>();
    var failed = 0;
    for (final a in addresses) {
      WebSocket.connect(
            'ws://$a:$port/kopru',
            compression: CompressionOptions.compressionOff,
          )
          .timeout(const Duration(seconds: 4))
          .then((ws) {
            if (done.isCompleted) {
              ws.close();
            } else {
              done.complete((ws, a));
            }
          })
          .catchError((Object _) {
            if (++failed == addresses.length && !done.isCompleted) {
              done.completeError(unreachable);
            }
          });
    }
    return done.future;
  }
}
