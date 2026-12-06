import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/data/services/firestore_store.dart';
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

  test('hesap silinirken üyelikten çıkılır ve kullanıcı ayarları silinir', () async {
    final db = FakeFirebaseFirestore();
    await db.doc('companies/c1').set(const Company(name: 'Üyesi', taxId: '1', advisorUid: 'adv', memberUids: ['u1', 'u2']).toMap());
    await db.doc('companies/c2').set(const Company(name: 'Başkası', taxId: '1', advisorUid: 'adv', memberUids: ['u2']).toMap());
    await db.doc('users/u1').set({'role': 'client'});
    final s = FirestoreStore('u1', db: db);
    await pumpEventQueue();
    await s.leaveAll();
    expect((await db.doc('companies/c1').get()).data()!['memberUids'], ['u2']);
    expect((await db.doc('companies/c2').get()).data()!['memberUids'], ['u2']);
    expect((await db.doc('users/u1').get()).exists, isFalse);
    await s.close();
  });
}
