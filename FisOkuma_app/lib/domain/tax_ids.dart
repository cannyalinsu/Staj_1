/// Vergi kimlik numarası (10 hane) kontrol hanesi.
bool isValidVkn(String s) {
  if (!RegExp(r'^\d{10}$').hasMatch(s)) return false;
  final d = s.codeUnits.map((c) => c - 48).toList();
  var sum = 0;
  for (var i = 0; i < 9; i++) {
    final t = (d[i] + 9 - i) % 10;
    var v = (t * (1 << (9 - i))) % 9;
    if (t != 0 && v == 0) v = 9;
    sum += v;
  }
  return (10 - sum % 10) % 10 == d[9];
}

/// T.C. kimlik numarası (11 hane).
bool isValidTckn(String s) {
  if (!RegExp(r'^[1-9]\d{10}$').hasMatch(s)) return false;
  final d = s.codeUnits.map((c) => c - 48).toList();
  final odd = d[0] + d[2] + d[4] + d[6] + d[8];
  final even = d[1] + d[3] + d[5] + d[7];
  if (((odd * 7 - even) % 10 + 10) % 10 != d[9]) return false;
  return d.take(10).reduce((a, b) => a + b) % 10 == d[10];
}

/// Nihai tüketici yer tutucuları (1111111111 / 11111111111).
bool isPlaceholderId(String s) => s == '1111111111' || s == '11111111111';

bool isValidTaxId(String s) =>
    isPlaceholderId(s) || (s.length == 10 ? isValidVkn(s) : isValidTckn(s));
