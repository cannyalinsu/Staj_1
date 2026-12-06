import 'dart:math';

final _rnd = Random.secure();
const _chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';

/// Firestore biçiminde 20 karakterlik kimlik.
String newId() => String.fromCharCodes(Iterable.generate(20, (_) => _chars.codeUnitAt(_rnd.nextInt(_chars.length))));

/// Davet kodu: karışmayan harf ve rakamlardan 6 karakter (0/O, 1/I yok).
String inviteCode() {
  const safe = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  return String.fromCharCodes(Iterable.generate(6, (_) => safe.codeUnitAt(_rnd.nextInt(safe.length))));
}

/// ETTN için rastgele UUID (sürüm 4).
String uuid4() {
  final b = List<int>.generate(16, (_) => _rnd.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

/// GİB fatura numarası: 3 harf seri + yıl + 9 haneli sıra (16 karakter).
String invoiceNumber(String series, int year, int seq) => '$series$year${seq.toString().padLeft(9, '0')}';
