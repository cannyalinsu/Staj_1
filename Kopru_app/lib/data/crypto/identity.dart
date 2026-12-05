import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';

/// Kimlik tohumunu işletim sisteminin anahtar kasasıyla şifreler (Windows'ta
/// DPAPI: yalnız aynı kullanıcı, aynı bilgisayarda açabilir).
abstract interface class SeedVault {
  List<int> seal(List<int> seed);

  /// Açılamazsa null.
  List<int>? open(List<int> sealed);
}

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
  /// [vault] verilirse tohum işletim sisteminin anahtar kasasıyla
  /// şifrelenmiş saklanır; eski düz kayıt ilk açılışta şifrelenir.
  static Future<Identity> loadOrCreate(
    File file,
    String name, {
    SeedVault? vault,
  }) async {
    Future<void> store(List<int> seed) async {
      await file.parent.create(recursive: true);
      await file.writeAsString(
        jsonEncode(
          vault == null
              ? {'seed': base64Encode(seed)}
              : {'sealed': base64Encode(vault.seal(seed))},
        ),
      );
    }

    if (await file.exists()) {
      try {
        final m = jsonDecode(await file.readAsString()) as Map<String, Object?>;
        final sealed = m['sealed'];
        if (sealed is String && vault != null) {
          final seed = vault.open(base64Decode(sealed));
          if (seed != null) return await fromSeed(seed, name);
        } else {
          final seed = base64Decode(m['seed']! as String);
          if (vault != null) await store(seed);
          return await fromSeed(seed, name);
        }
      } on Object {
        // Bozuk dosya: yeni kimlik üretilir, eski eşleşmeler geçersiz kalır.
      }
    }
    final seed = SecretKeyData.random(length: 32).bytes;
    await store(seed);
    return fromSeed(seed, name);
  }

  static Future<String> idOf(List<int> publicKey) async {
    final h = await Sha256().hash(publicKey);
    return [
      for (final b in h.bytes.take(6)) b.toRadixString(16).padLeft(2, '0'),
    ].join();
  }
}
