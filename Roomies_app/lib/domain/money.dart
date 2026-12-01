/// Para her yerde kuruş (tam sayı) tutulur; yuvarlama hatası olmaz.
abstract final class Money {
  /// 1.000.000 ₺
  static const max = 100000000;

  /// `125050` → `1.250,50 ₺`
  static String format(int kurus) {
    final abs = kurus.abs();
    final whole = '${abs ~/ 100}'.replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+$)'),
      (m) => '${m[1]}.',
    );
    final cents = '${abs % 100}'.padLeft(2, '0');
    return '${kurus < 0 ? '-' : ''}$whole,$cents ₺';
  }

  /// `1.250,50`, `1250.5`, `1.250` (bin iki yüz elli) ve `12,5` kabul edilir.
  /// Geçersizse veya sınır dışındaysa `null`.
  static int? parse(String input) {
    final text = input.replaceAll(RegExp(r'[\s₺]'), '');
    final m =
        RegExp(r'^(\d{1,3}(?:\.\d{3})+|\d+)(?:,(\d{1,2}))?$')
            .firstMatch(text) ??
        RegExp(r'^(\d+)\.(\d{1,2})$').firstMatch(text);
    if (m == null) return null;
    final digits = m[1]!.replaceAll('.', '');
    if (digits.length > 7) return null;
    final value =
        int.parse(digits) * 100 + int.parse((m[2] ?? '').padRight(2, '0'));
    return value < 1 || value > max ? null : value;
  }
}
