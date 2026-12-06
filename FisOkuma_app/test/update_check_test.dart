import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/data/services/update_check.dart';
import 'package:mizan/ui/app.dart';

void main() {
  test('sürüm sunucudaki en düşük sürümden eskiyse güncelleme istenir', () {
    expect(mustUpdate(4, 5), isTrue);
    expect(mustUpdate(5, 5), isFalse);
    expect(mustUpdate(6, 5), isFalse);
  });

  test('konsolda ondalık sayı olarak girilen sürüm de çalışır (5.0)', () {
    expect(mustUpdate(4, 5.0), isTrue);
    expect(mustUpdate(5, 5.0), isFalse);
  });

  test('ayar yoksa ya da bozuksa uygulama kilitlenmez', () {
    expect(mustUpdate(1, null), isFalse);
    expect(mustUpdate(1, '9'), isFalse);
    expect(mustUpdate(1, -1), isFalse);
  });

  test('ayar buluttaki config/app belgesinden okunur', () async {
    final db = FakeFirebaseFirestore();
    expect(await checkUpdate(3, db: db), isFalse, reason: 'belge yok');
    await db.doc('config/app').set({'minBuild': 4});
    expect(await checkUpdate(3, db: db), isTrue);
    expect(await checkUpdate(4, db: db), isFalse);
  });

  testWidgets('güncelleme gerekince uygulama yerine güncelleme ekranı çıkar', (t) async {
    await t.pumpWidget(MizanApp(update: ValueNotifier(true)));
    expect(find.text('Güncelleme gerekli'), findsOneWidget);
  });
}
