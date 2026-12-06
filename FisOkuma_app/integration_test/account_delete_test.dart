// Cihazda gerçek Firebase ve canlı kurallarla: firma silme (alt kayıtlarla) ve hesap silme.
// İki geçici hesap açar (müşavir ve mükellef), sonunda ikisini de siler; geride veri kalmaz.
// Çalıştırma: flutter test integration_test/account_delete_test.dart -d <cihaz>
import 'dart:io';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:integration_test/integration_test.dart';
import 'package:mizan/data/services/auth_service.dart';
import 'package:mizan/data/services/firestore_store.dart';
import 'package:mizan/domain/models/company.dart';
import 'package:mizan/domain/models/document.dart';
import 'package:mizan/domain/models/employee.dart';
import 'package:path_provider/path_provider.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('firma ve hesap silme canlı kurallarla çalışır, geride veri kalmaz', (t) async {
    await Firebase.initializeApp();
    final fs = FirebaseFirestore.instance;
    final auth = AuthService();
    final rnd = Random.secure();
    String password() => 'T${List.generate(12, (_) => rnd.nextInt(36).toRadixString(36)).join()}9';
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final (advMail, advPass) = ('silmus$stamp@mizan-test.dev', password());
    final (memMail, memPass) = ('silmuk$stamp@mizan-test.dev', password());
    final d = DateTime(2026, 12, 3);
    final tmp = (await getTemporaryDirectory()).path;

    Doc doc(String cid, String id, {String? image, DocStatus status = DocStatus.sent}) => Doc(
      id: id, companyId: cid, partyTaxId: '1234567890', date: d, total: 120, payment: Payment.card, createdAt: d,
      lines: const [VatLine(rate: 20, base: 100, vat: 20)], status: status, imagePath: image,
    );
    String image(String name) => (File('$tmp/$name.jpg')..writeAsBytesSync(img.encodeJpg(img.Image(width: 40, height: 60)))).path;
    Future<FirestoreStore> open() async {
      final s = FirestoreStore(FirebaseAuth.instance.currentUser!.uid);
      for (var i = 0; i < 50 && !s.ready; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      return s;
    }

    Future<void> settle(FirestoreStore s) async {
      await fs.waitForPendingWrites();
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(s.failedWrites, 0, reason: 'kurallar bir yazmayı reddetti');
    }

    // 1. Müşavir: firma X, onaylı belge (görselli), personel, mükellef daveti.
    expect(await auth.register('Müşavir', advMail, advPass), isNull);
    final adv = await open();
    final x = 'silx$stamp';
    await adv.saveCompany(Company(id: x, name: 'Silme Test X', taxId: '1234567890', advisorUid: FirebaseAuth.instance.currentUser!.uid));
    await adv.saveDoc(doc(x, 'x1', image: image('x1'), status: DocStatus.approved));
    final e = Employee(id: 'xe', companyId: x, name: 'Ayşe', tckn: '10000000146', gross: 40000, start: d);
    await adv.saveRecord('employees', e.id!, e.toMap());
    await settle(adv);
    final code = await adv.createInvite(x, InviteRole.member);
    await adv.close();
    await auth.signOut();

    // 2. Mükellef: X'e katılır; müşavirsiz kendi firması Y (gönderilmiş, görselli belge).
    expect(await auth.register('Mükellef', memMail, memPass), isNull);
    var mem = await open();
    expect(await mem.join(code, asAdvisor: false), isNull);
    final memUid = FirebaseAuth.instance.currentUser!.uid;
    final y = 'sily$stamp';
    await mem.saveCompany(Company(id: y, name: 'Silme Test Y', taxId: '1234567890', memberUids: [memUid]));
    await settle(mem);
    await mem.close();
    mem = await open(); // Y'nin dinleyicisi kurulsun
    await mem.saveDoc(doc(y, 'y1', image: image('y1')));
    await settle(mem);

    // 3. Mükellef Y'nin sorumlusu, X'in değil.
    final mine = await mem.companies();
    expect(mine.firstWhere((c) => c.id == y).isResponsible(memUid), isTrue);
    expect(mine.firstWhere((c) => c.id == x).isResponsible(memUid), isFalse);

    // 4. Y'yi siler (belge + görsel dahil), sonra hesabını: X'ten ayrılır.
    await mem.deleteCompany(y);
    await settle(mem);
    expect(await auth.reauthenticate(memPass), isNull);
    await mem.leaveAll();
    await mem.close();
    expect(await auth.deleteUser(), isNull);
    expect(FirebaseAuth.instance.currentUser, isNull);

    // 5. Müşavir: mükellef X'ten çıkmış; X'i alt kayıtlarıyla siler, hesabını siler.
    await FirebaseAuth.instance.signInWithEmailAndPassword(email: advMail, password: advPass);
    final adv2 = await open();
    final xs = (await fs.doc('companies/$x').get(const GetOptions(source: Source.server))).data()!;
    expect(xs['memberUids'], isEmpty, reason: 'mükellef firmadan ayrılmış olmalı');
    await adv2.deleteCompany(x);
    await settle(adv2);
    for (final sub in ['docs', 'employees']) {
      // Firma gittiği için kurallar okumayı reddeder ya da boş döner; ikisi de "kalmadı" demek.
      try {
        final left = await fs.collection('companies/$x/$sub').get(const GetOptions(source: Source.server));
        expect(left.size, 0, reason: '$sub kalmamalı');
      } on FirebaseException catch (err) {
        expect(err.code, 'permission-denied');
      }
    }
    await adv2.close();
    expect(await auth.reauthenticate(advPass), isNull);
    await fs.doc('users/${FirebaseAuth.instance.currentUser!.uid}').delete();
    expect(await auth.deleteUser(), isNull);
  });
}
