/// Karşıdan gelen metinde görünümü değiştiren karakterler: denetim
/// karakterleri ve yazı yönünü çeviren Unicode işaretleri (ör. U+202E ile
/// "faturaexe.pdf" aslında "fatura\u202Efdp.exe" olabilir).
final _hidden = RegExp(
  r'[\u0000-\u001F\u007F\u200E\u200F\u202A-\u202E\u2066-\u2069]',
);

/// [_hidden] karakterlerini siler.
String stripHidden(String s) => s.replaceAll(_hidden, '');

/// Karşının verdiği cihaz adı: gizli karakterler atılır, boşluklar
/// sadeleşir, 40 karakterle sınırlanır (onay penceresinde kandırıcı uzun
/// metin gösterilemesin).
String cleanDeviceName(Object? raw) {
  var n = raw is String ? raw : '';
  n = stripHidden(n).replaceAll(RegExp(r'\s+'), ' ').trim();
  final runes = n.runes.toList();
  if (runes.length > 40) n = String.fromCharCodes(runes.take(40)).trim();
  return n.isEmpty ? 'Cihaz' : n;
}
