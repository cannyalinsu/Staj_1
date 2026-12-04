import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';

/// Cihazın kalıcı kimliği: X25519 anahtar çifti. Eşleşmede karşı tarafa
/// açık anahtar verilir; sonraki bağlantılarda cihaz bununla tanınır.
class Identity {
  Identity._(this.name, this.keyPair, this.publicKey, this.id);

  final String name;
  final SimpleKeyPair keyPair;
  final List<int> publicKey;

  /// Açık anahtarın özetinden türeyen kısa kimlik (12 hex).
  final String id;

  static final _x25519 = X25519();

  static Future<Identity> fromSeed(List<int> seed, String name) async {
    final pair = await _x25519.newKeyPairFromSeed(seed);
    final pub = (await pair.extractPublicKey()).bytes;
    return Identity._(name, pair, pub, await idOf(pub));
  }

  static Future<Identity> generate(String name) async {
    final seed = SecretKeyData.random(length: 32).bytes;
    return fromSeed(seed, name);
  }

  /// [file] yoksa yeni kimlik üretip yazar. Ad her açılışta [name] olur.
  static Future<Identity> loadOrCreate(File file, String name) async {
    if (await file.exists()) {
      try {
        final m = jsonDecode(await file.readAsString()) as Map<String, Object?>;
        return await fromSeed(base64Decode(m['seed'] as String), name);
      } on Object {
        // Bozuk dosya: yeni kimlik üretilir, eski eşleşmeler geçersiz kalır.
      }
    }
    final seed = SecretKeyData.random(length: 32).bytes;
    await file.parent.create(recursive: true);
    await file.writeAsString(jsonEncode({'seed': base64Encode(seed)}));
    return fromSeed(seed, name);
  }

  static Future<String> idOf(List<int> publicKey) async {
    final h = await Sha256().hash(publicKey);
    return [
      for (final b in h.bytes.take(6)) b.toRadixString(16).padLeft(2, '0'),
    ].join();
  }
}
