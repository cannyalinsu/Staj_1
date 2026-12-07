import 'dart:math';

final _rnd = Random.secure();
const _chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';

/// Firestore biçiminde 20 karakterlik kimlik.
String newId() => String.fromCharCodes(Iterable.generate(20, (_) => _chars.codeUnitAt(_rnd.nextInt(_chars.length))));

/// Davet kodu: karışmayan harf ve rakamlardan 8 karakter (0/O, 1/I yok). 32^8 ≈ 1,1 trilyon olasılık;
/// tek kullanımlık ve en çok 7 gün geçerli olmasıyla birlikte deneme yanılmaya dayanıklı.
/// Kurallar da bu biçimi ister (firestore.rules, invites).
const inviteLength = 8;
const _inviteChars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

String inviteCode() =>
    String.fromCharCodes(Iterable.generate(inviteLength, (_) => _inviteChars.codeUnitAt(_rnd.nextInt(_inviteChars.length))));

final _invitePattern = RegExp('^[$_inviteChars]{$inviteLength}\$');
bool isInviteCode(String s) => _invitePattern.hasMatch(s);

/// Mizan sunucusunun davet kodu (Mizan.Domain CompanyInvite): 10 karakter, L de yok.
const apiInviteLength = 10;
final _apiInvitePattern = RegExp('^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{$apiInviteLength}\$');
bool isApiInviteCode(String s) => _apiInvitePattern.hasMatch(s);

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
