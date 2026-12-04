import 'package:cryptography/cryptography.dart';

/// El sıkışmadan çıkan oturum anahtarları.
class SessionKeys {
  const SessionKeys(this.send, this.receive, this.verification);

  final SecretKey send;
  final SecretKey receive;

  /// İki ekranda gösterilen 6 haneli doğrulama kodu. Arada biri varsa
  /// (MITM) iki tarafın kodu farklı çıkar.
  final String verification;
}

final _x25519 = X25519();

/// Noise benzeri anahtar türetme: geçici–geçici anahtar anlaşmasına ek
/// olarak her iki tarafın kalıcı anahtarı da karışır; kalıcı özel anahtarı
/// olmayan taraf aynı anahtarlara ulaşamaz.
///
/// [initiator] bağlanan taraf (telefon). [transcript] iki merhaba mesajının
/// ham metni; oturum bunlara bağlanır.
Future<SessionKeys> deriveSessionKeys({
  required bool initiator,
  required SimpleKeyPair staticPair,
  required SimpleKeyPair ephemeralPair,
  required List<int> remoteStatic,
  required List<int> remoteEphemeral,
  required List<int> transcript,
}) async {
  Future<List<int>> dh(SimpleKeyPair mine, List<int> theirs) async {
    final k = await _x25519.sharedSecretKey(
      keyPair: mine,
      remotePublicKey: SimplePublicKey(theirs, type: KeyPairType.x25519),
    );
    return k.extractBytes();
  }

  final ee = await dh(ephemeralPair, remoteEphemeral);
  // Sıra iki tarafta aynı olmalı: (istemci geçici, sunucu kalıcı),
  // (istemci kalıcı, sunucu geçici).
  final List<int> es, se;
  if (initiator) {
    es = await dh(ephemeralPair, remoteStatic);
    se = await dh(staticPair, remoteEphemeral);
  } else {
    es = await dh(staticPair, remoteEphemeral);
    se = await dh(ephemeralPair, remoteStatic);
  }

  final salt = (await Sha256().hash(transcript)).bytes;
  final okm = await Hkdf(hmac: Hmac.sha256(), outputLength: 68)
      .deriveKey(
        secretKey: SecretKey([...ee, ...es, ...se]),
        nonce: salt,
        info: 'kopru v1'.codeUnits,
      )
      .then((k) => k.extractBytes());

  final c2s = SecretKey(okm.sublist(0, 32));
  final s2c = SecretKey(okm.sublist(32, 64));
  final n =
      (okm[64] << 24 | okm[65] << 16 | okm[66] << 8 | okm[67]) & 0x7fffffff;
  final code = (n % 1000000).toString().padLeft(6, '0');
  return initiator ? SessionKeys(c2s, s2c, code) : SessionKeys(s2c, c2s, code);
}
