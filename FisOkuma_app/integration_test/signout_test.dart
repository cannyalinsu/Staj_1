// Cihazda gerçek Firebase ile: çıkışta bulut önbelleği ve paylaşım dosyaları silinir, görsel yolu buluta gitmez.
// Geçici bir hesap açar, sonunda hesabı siler.
// Çalıştırma: flutter test integration_test/signout_test.dart -d <cihaz>
import 'dart:io';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mizan/data/repositories/ledger.dart';
import 'package:mizan/data/services/auth_service.dart';
import 'package:mizan/data/services/cloud_init.dart';
import 'package:mizan/data/services/sqlite_store.dart';
import 'package:mizan/domain/models/company.dart';
import 'package:mizan/domain/models/document.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('çıkış: önbellek ve paylaşım dosyaları silinir, görsel yolu buluta gitmez', (t) async {
    await initCloud();
    final rnd = Random.secure();
    final email = 'cikis${DateTime.now().millisecondsSinceEpoch}@mizan-test.dev';
    final password = 'T${List.generate(12, (_) => rnd.nextInt(36).toRadixString(36)).join()}9';
    final auth = FirebaseAuthService();
    expect(await auth.register('Çıkış Testi', email, password), isNull);

    final ledger = Ledger(await SqliteStore.open(), auth);
    await ledger.start();
    await ledger.useCloud();
    final cid = await ledger.saveCompany(const Company(name: 'Çıkış Testi Ltd', taxId: '1234567890'), mine: true);
    final id = await ledger.saveDoc(Doc(
      companyId: cid,
      partyTaxId: '1234567890',
      date: DateTime(2026, 12, 3),
      lines: const [VatLine(rate: 20, base: 100, vat: 20)],
      total: 120,
      payment: Payment.card,
      category: Category.office,
      createdAt: DateTime.now(),
      imagePath: '/data/user/0/com.murekkep.mizan/app_flutter/fis/ornek.jpg',
    ));
    await FirebaseFirestore.instance.waitForPendingWrites();

    // Görsel yolu sunucuya yazılmadı ama bu telefonda ekranda hâlâ var.
    final server = await FirebaseFirestore.instance.doc('companies/$cid/docs/$id').get(const GetOptions(source: Source.server));
    expect(server.exists, isTrue, reason: 'belge sunucuya ulaşmalı');
    expect(server.data()!.containsKey('imagePath'), isFalse);
    expect(ledger.doc(id)?.imagePath, isNotNull);

    // Paylaşım klasöründe kalmış bir dosya (share_files_io.dart ile aynı yer).
    final shared = File(p.join((await getTemporaryDirectory()).path, 'paylasim', 'deneme.pdf'))
      ..createSync(recursive: true)
      ..writeAsBytesSync([1, 2, 3]);
    final db = Directory(p.join((await getApplicationSupportDirectory()).parent.path, 'databases'));
    List<String> cache() => [for (final f in db.listSync()) p.basename(f.path)].where((n) => n.startsWith('firestore.')).toList();
    expect(cache(), isNotEmpty, reason: 'giriş varken önbellek olmalı');

    expect(await ledger.signOut(), isTrue, reason: 'bekleyen yazma 8 sn içinde gitmedi (yavaş ağ ya da App Check jetonu)');
    expect(ledger.cloud, isFalse);
    expect(FirebaseAuth.instance.currentUser, isNull);
    expect(shared.existsSync(), isFalse, reason: 'paylaşım dosyası kalmamalı');
    expect(cache(), isEmpty, reason: 'çıkıştan sonra bulut önbelleği silinmeli');

    // Temizlik: belgeyi ve geçici hesabı sil (kurallar firma silmeye izin vermez; boş firma kalır).
    await FirebaseAuth.instance.signInWithEmailAndPassword(email: email, password: password);
    await FirebaseFirestore.instance.doc('companies/$cid/docs/$id').delete();
    await FirebaseAuth.instance.currentUser!.delete();
  });
}
