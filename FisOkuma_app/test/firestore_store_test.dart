import 'dart:io';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:mizan/data/services/firestore_store.dart';
import 'package:mizan/domain/models/document.dart';

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('mizan'));
  tearDown(() => tmp.deleteSync(recursive: true));

  Doc doc(String? path) => Doc(
    id: 'd1', companyId: 'c1', partyTaxId: '1234567890', date: DateTime(2026, 12, 3), total: 120,
    payment: Payment.card, createdAt: DateTime(2026, 12, 3), lines: const [VatLine(rate: 20, base: 100, vat: 20)],
    imagePath: path,
  );

  test('görsel buluta yüklenince telefondaki kopyası silinir, yolu buluta yazılmaz', () async {
    final file = File('${tmp.path}/fis.jpg')..writeAsBytesSync(img.encodeJpg(img.Image(width: 40, height: 60)));
    final db = FakeFirebaseFirestore();
    final store = FirestoreStore('u1', db: db);
    await store.saveDoc(doc(file.path));
    // Silme gerçek disk işlemi; tam takım koşarken olay kuyruğunu boşaltmak yetmiyordu (ara sıra düşüyordu).
    for (var i = 0; i < 100 && file.existsSync(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    await pumpEventQueue();

    final cloud = await db.doc('companies/c1/docs/d1').get();
    expect(cloud.data()!['hasImage'], isTrue);
    expect(cloud.data()!.containsKey('imagePath'), isFalse);
    expect((await db.doc('companies/c1/docs/d1/files/image').get()).exists, isTrue);
    expect(file.existsSync(), isFalse, reason: 'buluta giden görselin telefonda kopyası kalmamalı');
    final mine = (await store.docs()).single;
    expect(mine.hasImage, isTrue);
    expect(mine.imagePath, isNull);
    await store.close();
  });

  test('sunucu görseli reddederse telefondaki kopya silinmez', () async {
    final file = File('${tmp.path}/fis.jpg')..writeAsBytesSync(img.encodeJpg(img.Image(width: 40, height: 60)));
    // Görsel yazmayı reddeden kurallar (ör. App Check ya da onaylı belge).
    const rules = '''
service cloud.firestore {
  match /databases/{database}/documents {
    match /users/{u} { allow read, write: if true; }
    match /companies/{c} { allow read, write: if true; }
    match /companies/{c}/docs/{d} { allow read, write: if true; }
  }
}''';
    final store = FirestoreStore('u1', db: FakeFirebaseFirestore(securityRules: rules, authObject: Stream.value({'uid': 'u1'})));
    await store.saveDoc(doc(file.path));
    await pumpEventQueue();
    expect(store.failedWrites, 1);
    expect(file.existsSync(), isTrue, reason: 'buluta ulaşmayan görsel telefondan silinmemeli');
    await store.close();
  });

  test('görsel okunamazsa (buluta gidemezse) telefondaki kopya silinmez', () async {
    final file = File('${tmp.path}/bozuk.jpg')..writeAsBytesSync([1, 2, 3]);
    final store = FirestoreStore('u1', db: FakeFirebaseFirestore());
    await store.saveDoc(doc(file.path));
    await pumpEventQueue();
    expect(file.existsSync(), isTrue);
    expect((await store.docs()).single.imagePath, file.path);
    await store.close();
  });
}
