import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../../domain/protocol/packet.dart';
import '../../domain/text_safety.dart';
import '../crypto/identity.dart';
import '../crypto/session_keys.dart';
import 'frame_link.dart';

final _aead = AesGcm.with256bits();
const _macLength = 16;
const _handshakeTimeout = Duration(seconds: 8);

/// Bayt karşılaştırması; süre içeriğe göre değişmez.
bool sameBytes(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a[i] ^ b[i];
  }
  return diff == 0;
}

/// El sıkışmada karşı tarafın kendini tanıttığı bilgiler.
class Peer {
  const Peer(this.id, this.name, this.publicKey);
  final String id;
  final String name;
  final List<int> publicKey;
}

class HandshakeException implements Exception {
  const HandshakeException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Çerçeve bağlantısı (WebSocket ya da aracı sunucu) üstünde AES-256-GCM ile
/// şifreli, sıralı mesaj kanalı.
///
/// Her yönün kendi anahtarı ve sayaçla artan nonce'u var: tekrar oynatılan,
/// sırası bozulan ya da değiştirilen paket çözülemez ve bağlantı kapanır.
class SecureChannel {
  SecureChannel._(this._ws, this._it, this._keys, this.peer) {
    _pump();
  }

  final FrameLink _ws;
  final StreamIterator<Object?> _it;
  final SessionKeys _keys;
  final Peer peer;

  final _incoming = StreamController<Packet>.broadcast();
  final _done = Completer<void>();
  var _sent = 0;
  var _received = 0;
  var _closed = false;
  Future<void> _tail = Future.value();

  Stream<Packet> get packets => _incoming.stream;
  Future<void> get done => _done.future;
  bool get isClosed => _closed;

  /// İki ekranda karşılaştırılan 6 haneli kod.
  String get verification => _keys.verification;

  /// Paketler gönderiliş sırasıyla yollanır. Şifreleme hemen başlar (sıra
  /// numarası şimdi alınır), çerçeveler yine sırayla gider: Android'de yerel
  /// şifrelemenin gidiş-dönüş gecikmesi üst üste biner, dosya hızlanır.
  Future<void> send(Packet p) {
    if (_closed) return Future.error(StateError('Kanal kapalı'));
    final box = _aead.encrypt(
      p.encode(),
      secretKey: _keys.send,
      nonce: _nonce(_sent++),
    )..ignore();
    final next = _tail.then((_) async {
      final b = await box;
      if (_closed) throw StateError('Kanal kapalı');
      _ws.add(
        Uint8List(b.cipherText.length + _macLength)
          ..setAll(0, b.cipherText)
          ..setAll(b.cipherText.length, b.mac.bytes),
      );
    });
    _tail = next.catchError((_) {});
    return next;
  }

  /// Gelen çerçevelerin çözümü de paralel başlar, paketler sırayla verilir.
  Future<void> _pump() async {
    var order = Future<void>.value();
    try {
      while (await _it.moveNext()) {
        final data = _it.current;
        if (data is! List<int> || data.length < _macLength) {
          throw const FormatException('Beklenmeyen çerçeve');
        }
        final cut = data.length - _macLength;
        final clear = _aead.decrypt(
          SecretBox(
            data.sublist(0, cut),
            nonce: _nonce(_received++),
            mac: Mac(data.sublist(cut)),
          ),
          secretKey: _keys.receive,
        );
        // Hata sırası gelince ele alınır; o zamana dek "yakalanmadı" sayılmasın.
        clear.ignore();
        // Çözülemeyen paket: saldırı ya da bozulma, bağlantı kesilir.
        order = order
            .then((_) async {
              final c = await clear;
              if (!_closed) _incoming.add(Packet.decode(c));
            })
            .catchError((Object _) {
              close();
            });
      }
      await order;
    } on Object {
      // Bozuk çerçeve: bağlantı kesilir.
    } finally {
      await close();
    }
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _ws.close();
    await _incoming.close();
    _done.complete();
  }

  static List<int> _nonce(int counter) {
    final n = Uint8List(12);
    ByteData.sublistView(n).setUint64(4, counter);
    return n;
  }

  /// Bağlanan taraf (telefon).
  static Future<SecureChannel> initiate(FrameLink ws, Identity me) =>
      _handshake(ws, me, initiator: true);

  /// Bağlantıyı kabul eden taraf (bilgisayar).
  static Future<SecureChannel> accept(FrameLink ws, Identity me) =>
      _handshake(ws, me, initiator: false);

  /// Protokol sürümü. 2: telefon önce anahtarlarının özetini (taahhüt)
  /// yollar, bilgisayarın anahtarını gördükten sonra açar. Böylece araya
  /// giren biri iki ekranda aynı doğrulama kodunu çıkaracak anahtarı
  /// deneme yanılmayla seçemez (ZRTP'deki hash taahhüdü).
  static const version = 2;

  static Future<SecureChannel> _handshake(
    FrameLink ws,
    Identity me, {
    required bool initiator,
  }) async {
    final it = StreamIterator<Object?>(ws.frames);
    try {
      final eph = await X25519().newKeyPair();
      final ePub = (await eph.extractPublicKey()).bytes;
      final keys = {
        'name': me.name,
        's': base64Encode(me.publicKey),
        'e': base64Encode(ePub),
      };

      final String hello, welcome, reveal;
      final Map<Object?, Object?> theirs;
      if (initiator) {
        final commit = await Sha256().hash([...me.publicKey, ...ePub]);
        hello = jsonEncode({
          't': 'hello',
          'v': version,
          'c': base64Encode(commit.bytes),
        });
        ws.add(hello);
        welcome = await _readText(it);
        theirs = _parse(welcome, 'welcome');
        reveal = jsonEncode({'t': 'reveal', ...keys});
        ws.add(reveal);
      } else {
        hello = await _readText(it);
        final h = _parse(hello, 'hello');
        final commit = base64Decode(h['c']! as String);
        welcome = jsonEncode({'t': 'welcome', 'v': version, ...keys});
        ws.add(welcome);
        reveal = await _readText(it);
        theirs = _parse(reveal, 'reveal', versioned: false);
        final opened = await Sha256().hash([
          ...base64Decode(theirs['s']! as String),
          ...base64Decode(theirs['e']! as String),
        ]);
        if (!sameBytes(opened.bytes, commit)) {
          throw const HandshakeException('Anahtar taahhüdü tutmuyor');
        }
      }

      final rs = base64Decode(theirs['s']! as String);
      final re = base64Decode(theirs['e']! as String);
      if (rs.length != 32 || re.length != 32) {
        throw const HandshakeException('Geçersiz anahtar');
      }
      final session = await deriveSessionKeys(
        initiator: initiator,
        staticPair: me.keyPair,
        ephemeralPair: eph,
        remoteStatic: rs,
        remoteEphemeral: re,
        transcript: utf8.encode(hello + welcome + reveal),
      );
      final peer = Peer(
        await Identity.idOf(rs),
        cleanDeviceName(theirs['name']),
        rs,
      );
      return SecureChannel._(ws, it, session, peer);
    } on Object catch (e) {
      await ws.close();
      if (e is HandshakeException) rethrow;
      throw HandshakeException(
        e is TimeoutException ? 'Yanıt gelmedi' : 'El sıkışma başarısız',
      );
    }
  }

  static Map<Object?, Object?> _parse(
    String text,
    String type, {
    bool versioned = true,
  }) {
    final m = jsonDecode(text);
    if (m is! Map || m['t'] != type) {
      throw const HandshakeException('Beklenmeyen el sıkışma mesajı');
    }
    if (versioned && m['v'] != version) {
      throw const HandshakeException(
        'Uyumsuz sürüm: iki cihazda da Köprü güncel olmalı',
      );
    }
    return m;
  }

  /// İlk mesaj sınırsız büyük olabilir; el sıkışma mesajları küçüktür.
  static const _maxHandshakeText = 4096;

  static Future<String> _readText(StreamIterator<Object?> it) async {
    final has = await it.moveNext().timeout(_handshakeTimeout);
    if (!has || it.current is! String) {
      throw const HandshakeException('Bağlantı kapandı');
    }
    final text = it.current as String;
    if (text.length > _maxHandshakeText) {
      throw const HandshakeException('El sıkışma mesajı çok büyük');
    }
    return text;
  }
}
