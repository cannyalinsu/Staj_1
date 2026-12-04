/// "482913" → "482 913".
String groupCode(String code) =>
    code.length == 6 ? '${code.substring(0, 3)} ${code.substring(3)}' : code;

/// Kimliği dörtlü gruplar: "a1b2 c3d4 e5f6".
String fingerprint(String id) => [
  for (var i = 0; i < id.length; i += 4)
    id.substring(i, i + 4 > id.length ? id.length : i + 4),
].join(' ');

/// Geçen süre: "az önce", "5 dk önce", "3 sa önce", "2 gün önce".
String ago(DateTime t, [DateTime? now]) {
  final d = (now ?? DateTime.now()).difference(t);
  if (d.inMinutes < 1) return 'az önce';
  if (d.inHours < 1) return '${d.inMinutes} dk önce';
  if (d.inDays < 1) return '${d.inHours} sa önce';
  return '${d.inDays} gün önce';
}

/// Oturum süresi: "4:07" ya da "1:04:07".
String clock(Duration d) {
  String two(int n) => n.toString().padLeft(2, '0');
  final m = d.inMinutes.remainder(60), s = d.inSeconds.remainder(60);
  return d.inHours > 0 ? '${d.inHours}:${two(m)}:${two(s)}' : '$m:${two(s)}';
}

/// Türkçe büyük harf: "i" → "İ", "ı" → "I" (String.toUpperCase dile bakmaz).
String upperTr(String s) =>
    s.replaceAll('i', 'İ').replaceAll('ı', 'I').toUpperCase();

/// Saat:dakika ("09:41").
String clockOf(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
