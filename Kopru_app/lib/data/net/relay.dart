import 'dart:async';
import 'dart:io';

import 'package:cryptography/cryptography.dart';

import '../crypto/identity.dart';
import 'frame_link.dart';

/// İnternetteki aracı sunucu (Cloudflare Worker, Kopru_app/relay).
/// Aynı ağda olmayan iki cihazın şifreli çerçevelerini taşır; anahtarlar
/// yalnız cihazlarda olduğu için içeriği göremez. Yeni eşleşme buradan
/// yapılmaz: yalnız önceden eşleşmiş cihazlar bağlanır.
class Relay {
  const Relay(this.url);

  final Uri url;

  /// Uygulamayla gelen sunucu; adres boşsa uzaktan erişim yok.
  static final Relay? standard = standardUrl.isEmpty
      ? null
      : Relay(Uri.parse(standardUrl));
  static const standardUrl = 'wss://kopru-relay.kopru-relay.workers.dev';

  /// İki cihazın ortak odası: X25519(benim, onun) ortak sırrından türer.
  /// İki taraf da aynı değeri bulur; başkası hesaplayamaz.
  static Future<String> room(Identity me, List<int> peerKey) async {
    final shared = await X25519().sharedSecretKey(
      keyPair: me.keyPair,
      remotePublicKey: SimplePublicKey(peerKey, type: KeyPairType.x25519),
    );
    final key = await Hkdf(
      hmac: Hmac.sha256(),
      outputLength: 32,
    ).deriveKey(secretKey: shared, info: 'kopru relay room v1'.codeUnits);
    return [
      for (final b in await key.extractBytes())
        b.toRadixString(16).padLeft(2, '0'),
    ].join();
  }

  /// Odaya [role] ("host" ya da "phone") olarak girer ve karşı taraf gelene
  /// dek bekler. [wait] verilirse o sürede gelmezse hata.
  Future<RelayLink> join(String room, String role, {Duration? wait}) async {
    final ws = await WebSocket.connect(
      url
          .replace(path: '/v1/$room', queryParameters: {'role': role})
          .toString(),
      compression: CompressionOptions.compressionOff,
    ).timeout(const Duration(seconds: 10));
    // Protokol ping'i: sunucu uyandırılmadan yanıtlanır, ücret yazılmaz;
    // NAT'ın boş bağlantıyı düşürmesini önler.
    ws.pingInterval = const Duration(seconds: 30);
    final link = RelayLink._(ws);
    try {
      final ready = link._ready.future;
      await (wait == null ? ready : ready.timeout(wait));
      return link;
    } on Object {
      await link.close();
      rethrow;
    }
  }
}

/// Aracı sunucu bağlantıyı sınır yüzünden kapattı.
class RelayRefused implements Exception {
  const RelayRefused(this.code);

  /// Günlük kota doldu (oda, IP ya da sunucu); UTC gece yarısı sıfırlanır.
  static const quotaCode = 4029;

  /// Çok sık bağlantı ya da çok hızlı mesaj.
  static const floodCode = 4008;

  final int code;
  bool get quota => code == quotaCode;

  @override
  String toString() => quota ? 'Aracı kotası doldu' : 'Aracı yavaşlattı';
}

/// Aracı sunucu üstünden giden bağlantı. Sunucunun "relay:" ile başlayan
/// kendi mesajları ayıklanır; geri kalanı karşı cihazdan gelir.
class RelayLink implements FrameLink {
  RelayLink._(this._ws) {
    _ws.listen(
      (data) {
        if (data is String && data.startsWith('relay:')) {
          if (data == 'relay:ready' && !_ready.isCompleted) _ready.complete();
          return;
        }
        // Hazır olmadan gelen çerçeve beklenmez: yok sayılır.
        if (_ready.isCompleted) _frames.add(data);
      },
      onDone: _finish,
      onError: (Object _) => _finish(),
      cancelOnError: true,
    );
  }

  final WebSocket _ws;
  final _ready = Completer<void>();
  final _frames = StreamController<Object?>();

  /// Sunucunun kapanış kodu (ör. [RelayRefused.quotaCode]).
  int? get closeCode => _ws.closeCode;

  void _finish() {
    if (!_ready.isCompleted) {
      final code = _ws.closeCode;
      _ready.completeError(
        code == RelayRefused.quotaCode || code == RelayRefused.floodCode
            ? RelayRefused(code!)
            : const SocketException('Aracı bağlantı kapandı'),
      );
    }
    if (!_frames.isClosed) _frames.close();
  }

  @override
  Stream<Object?> get frames => _frames.stream;

  @override
  void add(Object data) => _ws.add(data);

  @override
  Future<void> close() async {
    await _ws.close().catchError((_) {});
    _finish();
  }
}
