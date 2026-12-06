import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/domain/ids.dart';

void main() {
  test('davet kodu 8 karakter: 32^8 ≈ 1,1 trilyon olasılık, deneme yanılmaya dayanıklı', () {
    expect(inviteLength, 8);
    final codes = {for (var i = 0; i < 2000; i++) inviteCode()};
    expect(codes.length, 2000, reason: 'çakışma olmamalı');
    for (final c in codes) {
      expect(c, matches(RegExp(r'^[A-HJ-NP-Z2-9]{8}$')), reason: 'karışan harf (0/O, 1/I) olmamalı');
      expect(isInviteCode(c), isTrue);
    }
  });

  test('girilen kod biçimi denetlenir', () {
    expect(isInviteCode('ABCDEF'), isFalse, reason: 'eski 6 karakterli kod artık geçmez');
    expect(isInviteCode('ABCDEFG0'), isFalse, reason: '0 alfabede yok');
    expect(isInviteCode('abcdefgh'), isFalse, reason: 'küçük harf (ekran büyütür)');
    expect(isInviteCode('ABCD EFG'), isFalse);
  });
}
