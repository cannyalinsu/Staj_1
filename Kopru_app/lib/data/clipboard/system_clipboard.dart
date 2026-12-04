/// Bilgisayarın panosu. Windows'ta win32, testlerde sahte sınıf.
abstract interface class SystemClipboard {
  /// Pano her değiştiğinde artan sayı; içeriği okumadan değişikliği anlamak
  /// için.
  int get sequence;

  /// Panodaki metin; metin yoksa ya da pano meşgulse null.
  Future<String?> read();

  Future<void> write(String text);
}

/// Panosu olmayan platformlar için.
class NoClipboard implements SystemClipboard {
  const NoClipboard();
  @override
  int get sequence => 0;
  @override
  Future<String?> read() async => null;
  @override
  Future<void> write(String text) async {}
}
