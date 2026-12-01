import 'dart:math';

/// Eve katılma kodu. Karışan karakterler (0/O, 1/I/L) kullanılmaz.
abstract final class InviteCode {
  static const length = 6;
  static const _alphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  static const _scheme = 'roomies:';
  static final _random = Random.secure();

  static String generate() => List.generate(
    length,
    (_) => _alphabet[_random.nextInt(_alphabet.length)],
  ).join();

  static String toQr(String code) => '$_scheme$code';

  /// Elle yazılan veya QR ile okunan metni koda çevirir; geçersizse `null`.
  static String? parse(String input) {
    var text = input.trim();
    if (text.toLowerCase().startsWith(_scheme)) {
      text = text.substring(_scheme.length);
    }
    text = text.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();
    if (text.length != length) return null;
    for (final c in text.split('')) {
      if (!_alphabet.contains(c)) return null;
    }
    return text;
  }
}
