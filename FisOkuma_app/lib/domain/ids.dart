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
