import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:mizan/data/repositories/ledger.dart';
import 'package:mizan/data/services/api_auth.dart';
import 'package:mizan/data/services/api_client.dart';
import 'package:mizan/data/services/api_store.dart';
import 'package:mizan/data/services/sqlite_store.dart';
import 'package:mizan/domain/models/document.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Gerçek Mizan sunucusuyla uçtan uca deneme. Yalnız ortam değişkenleri verilince çalışır:
///   MIZAN_API_LIVE=http://localhost:5255  MIZAN_INVITE=(web panelinden alınan 10 karakterlik kod)
///   MIZAN_COMPANY=(firma kimliği)
/// Sahte sunucuyla yazılan testlerin (api_test) gerçek sözleşmeye uyduğunu doğrular.
void main() {
  final base = Platform.environment['MIZAN_API_LIVE'];
  final invite = Platform.environment['MIZAN_INVITE'];
  final company = Platform.environment['MIZAN_COMPANY'];
  final skip = base == null || invite == null || company == null ? 'MIZAN_API_LIVE, MIZAN_INVITE, MIZAN_COMPANY verilmedi' : null;

  test('davetle kayıt, belge ekle-düzelt-gönder, taslak sil, çıkış', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final local = await SqliteStore.open(path: inMemoryDatabasePath);
    final vault = MemorySessionVault();
    final api = ApiClient(base!, vault);
    final auth = ApiAuth(api);
    final email = 'mukellef${DateTime.now().microsecondsSinceEpoch}@mizan-test.dev';

    expect(await auth.register('Mehmet Demir', email, 'uzun-bir-sifre-2', invite: invite!), isNull);
    final ledger = Ledger(local, auth, cloudStore: (u) => ApiStore(api, local, u.uid, poll: const Duration(hours: 1)));
    await ledger.useCloud();
    expect((ledger.role, ledger.myCompany?.id, ledger.myCompany?.hasCar, ledger.myCompany?.taxOffice),
        (Role.client, company, true, 'Kadıköy'));

    // Taslak: düzelt, gönder.
    final id = await ledger.saveDoc(Doc(
      companyId: company!,
      status: DocStatus.draft,
      source: DocSource.ocr,
      partyName: 'Lokanta',
      partyTaxId: '1234567890',
      number: '0042',
      date: DateTime(2026, 12, 3),
      lines: [VatLine.fromGross(10, 1200)],
      total: 1200,
      payment: Payment.card,
      category: Category.food,
      uncertain: const {'total'},
      createdAt: DateTime.now(),
    ));
    await ledger.saveDoc(ledger.doc(id)!.copyWith(total: () => 1250, lines: [VatLine.fromGross(10, 1250)]));
    await ledger.setStatus([id], DocStatus.sent);
    expect((ledger.doc(id)!.status, ledger.doc(id)!.total), (DocStatus.sent, 1250.0));
    expect(ledger.doc(id)!.uncertain, {'total'});

    // Gönderilmiş belge değişmez, silinmez: sunucunun Türkçe iletisi.
    await expectLater(ledger.saveDoc(ledger.doc(id)!.copyWith(total: () => 1)), throwsA(isA<ApiException>()));
    await expectLater(ledger.deleteDoc(id), throwsA(isA<ApiException>()));

    // Satış faturası kalemleriyle; taslak silinir.
    final sale = await ledger.saveDoc(Doc(
      companyId: company,
      direction: Direction.sale,
      type: DocType.eArchive,
      status: DocStatus.draft,
      partyName: 'Müşteri A.Ş.',
      items: const [InvoiceItem(name: 'Danışmanlık', qty: 2, price: 500, rate: 20)],
      lines: [const VatLine(rate: 20, base: 1000, vat: 200)],
      total: 1200,
      partyAddress: 'Moda Cad. 1',
      partyTaxOffice: 'Kadıköy',
      createdAt: DateTime.now(),
    ));
    expect(ledger.doc(sale)!.items.single.name, 'Danışmanlık');
    await ledger.deleteDoc(sale);

    // Fiş görüntüsü: EXIF'siz yüklenir, telefondaki kopya silinir, başka cihaz da indirir.
    final photo = File('${Directory.systemTemp.createTempSync('mizan-canli').path}/foto.jpg');
    final raw = img.Image(width: 40, height: 20);
    raw.exif.imageIfd.make = 'Telefon Marka';
    photo.writeAsBytesSync(img.encodeJpg(raw));
    await ledger.saveDoc(ledger.doc(id)!.copyWith(imagePath: () => photo.path));
    expect((ledger.doc(id)!.hasImage, photo.existsSync()), (true, false));
    final stored = img.decodeJpg((await ledger.image(ledger.doc(id)!))!)!;
    expect((stored.width, stored.exif.isEmpty), (40, true));

    // Başka cihazdan bakan aynı belgeleri görür.
    final second = ApiClient(base, MemorySessionVault());
    await second.login(email, 'uzun-bir-sifre-2');
    final rows = await second.call('GET', 'api/firmalar/$company/belgeler') as List;
    expect(rows.map((r) => (r as Map)['id']), [id]);
    expect((await second.download('api/belgeler/$id/gorsel')).length, greaterThan(100));

    // Çıkış iki cihazı da düşürür.
    expect(await ledger.signOut(), isTrue);
    await expectLater(second.call('GET', 'api/ben'), throwsA(isA<SessionLost>()));

    // Hesap silme: şifre yeniden sorulur; belge firmada kalır.
    final again = ApiAuth(ApiClient(base, MemorySessionVault()));
    expect(await again.signIn(email, 'uzun-bir-sifre-2'), isNull);
    expect(await again.deleteAccount('yanlis-sifre-123'), contains('Şifre yanlış'));
    expect(await again.deleteAccount('uzun-bir-sifre-2'), isNull);
    expect(await again.signIn(email, 'uzun-bir-sifre-2'), isNotNull);
  }, skip: skip);
}
