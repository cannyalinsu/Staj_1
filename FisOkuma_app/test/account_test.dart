import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/domain/models/company.dart';

void main() {
  group('firmanın sorumlusu (hesap silinmeden önce firması silinmeli)', () {
    test('müşavir sorumludur', () {
      expect(const Company(name: 'A', taxId: '1', advisorUid: 'u1', memberUids: ['u2']).isResponsible('u1'), isTrue);
    });
    test('müşaviri olmayan firmanın tek üyesi sorumludur', () {
      expect(const Company(name: 'A', taxId: '1', memberUids: ['u1']).isResponsible('u1'), isTrue);
    });
    test('müşaviri olan firmanın üyesi sorumlu değildir, ayrılır', () {
      expect(const Company(name: 'A', taxId: '1', advisorUid: 'adv', memberUids: ['u1']).isResponsible('u1'), isFalse);
    });
    test('başka üyesi olan müşavirsiz firmada da sorumlu değildir', () {
      expect(const Company(name: 'A', taxId: '1', memberUids: ['u1', 'u2']).isResponsible('u1'), isFalse);
    });
    test('giriş yoksa kimse sorumlu değildir', () {
      expect(const Company(name: 'A', taxId: '1').isResponsible(null), isFalse);
    });
  });
}
