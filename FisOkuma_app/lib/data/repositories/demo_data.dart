import '../../domain/ids.dart';
import '../../domain/models/asset.dart';
import '../../domain/models/company.dart';
import '../../domain/models/document.dart';
import '../../domain/models/employee.dart';
import '../../domain/models/move.dart';
import '../../domain/tax_ids.dart';
import '../services/ledger_store.dart';

/// Son hanesi hesaplanmış geçerli VKN.
String _vkn(String nine) => [for (var i = 0; i < 10; i++) '$nine$i'].firstWhere(isValidVkn);

/// Kontrol kuyruğunda her durumdan örnek olan veri.
Future<void> seedDemo(LedgerStore s, DateTime now) async {
  final yilmazId = _vkn('482915736');
  const yilmaz = 'demo-yilmaz', deniz = 'demo-deniz', ece = 'demo-ece';
  await s.saveCompany(Company(
    id: yilmaz,
    name: 'Yılmaz Gıda Ltd.',
    taxId: yilmazId,
    hasCar: true,
    taxOffice: 'Kadıköy',
    address: 'Bahariye Cd. 41, Kadıköy/İstanbul',
  ));
  await s.saveCompany(Company(id: deniz, name: 'Deniz Kırtasiye', taxId: _vkn('305118842'), bookType: BookType.business));
  await s.saveCompany(Company(id: ece, name: 'Ece Tasarım', taxId: _vkn('771204593'), bookType: BookType.freelance));
  await s.setSetting('company', yilmaz);

  DateTime day(int back) => DateTime(now.year, now.month, now.day - back);
  var n = 0;
  Future<Doc> add(
    String company,
    int back,
    String seller,
    List<VatLine> lines, {
    DocType type = DocType.receipt,
    DocStatus status = DocStatus.sent,
    DocSource source = DocSource.ocr,
    Category category = Category.other,
    Payment payment = Payment.card,
    double? total,
    String? buyer,
    String? note,
    Set<String> uncertain = const {},
    Direction direction = Direction.purchase,
  }) async {
    n++;
    final gross = lines.fold(0.0, (a, l) => a + l.gross);
    final doc = Doc(
      id: newId(),
      companyId: company,
      direction: direction,
      type: type,
      status: status,
      source: source,
      partyName: seller,
      partyTaxId: _vkn('${100000000 + n * 7919}'),
      buyerTaxId: buyer,
      number: '${1000 + n}',
      zNo: type == DocType.receipt ? '${200 + n}' : null,
      ettn: type.isInvoice ? 'demo-$n' : null,
      date: day(back),
      lines: lines,
      total: total ?? double.parse(gross.toStringAsFixed(2)),
      payment: payment,
      category: category,
      note: note,
      uncertain: uncertain,
      createdAt: day(back),
    );
    await s.saveDoc(doc);
    return doc;
  }

  const v20 = VatLine(rate: 20, base: 2000, vat: 400);
  await add(yilmaz, 0, 'Yıldız Petrol', [v20], category: Category.fuel);
  await add(yilmaz, 0, 'Kardeşler Market', const [
    VatLine(rate: 1, base: 297.03, vat: 2.97),
    VatLine(rate: 10, base: 250, vat: 25),
    VatLine(rate: 20, base: 416.67, vat: 83.33),
  ], category: Category.market);
  await add(yilmaz, 1, 'Anka Telekom', const [VatLine(rate: 20, base: 1041.58, vat: 208.32)],
      type: DocType.eArchive, source: DocSource.qr, category: Category.utility, payment: Payment.bank, buyer: yilmazId);
  await add(yilmaz, 1, 'Simitçi Hasan', const [VatLine(rate: 10, base: 150, vat: 15)],
      total: 186.5, category: Category.food, payment: Payment.cash, uncertain: {'total'});
  await add(yilmaz, 2, 'Av. Mehmet Kaya', const [VatLine(rate: 20, base: 10000, vat: 2000)],
      type: DocType.freelance, source: DocSource.qr, category: Category.service, payment: Payment.bank, buyer: yilmazId, total: 10000);
  await add(yilmaz, 2, 'Ofis Dünyası', const [VatLine(rate: 18, base: 500, vat: 90)], category: Category.office);
  await add(yilmaz, 3, 'Hızlı Kargo', const [VatLine(rate: 20, base: 125, vat: 25)], category: Category.cargo);
  await add(yilmaz, 4, 'Merkez Otopark', const [VatLine(rate: 20, base: 100, vat: 20)],
      category: Category.transport, status: DocStatus.approved, payment: Payment.cash);
  await add(yilmaz, 5, 'Bulut Mobilya', const [VatLine(rate: 20, base: 8500, vat: 1700)],
      type: DocType.eInvoice, source: DocSource.qr, category: Category.fixture, payment: Payment.bank, buyer: yilmazId,
      status: DocStatus.question, note: 'Bu masa hangi şubede kullanılıyor? Faturaya şube adresi yazılmamış.');
  await add(yilmaz, 6, 'Ege Lokantası', const [VatLine(rate: 10, base: 800, vat: 80)],
      category: Category.food, status: DocStatus.draft);

  await add(deniz, 0, 'Toptan Kağıt A.Ş.', const [VatLine(rate: 20, base: 12500, vat: 2500)],
      type: DocType.eInvoice, source: DocSource.qr, category: Category.goods, payment: Payment.credit);
  await add(deniz, 1, 'Yıldız Petrol', const [VatLine(rate: 20, base: 1000, vat: 200)], category: Category.fuel);
  await add(ece, 1, 'Bulut Yazılım', const [VatLine(rate: 20, base: 750, vat: 150)],
      type: DocType.eArchive, source: DocSource.qr, category: Category.service, payment: Payment.card);

  // Satışlar ve geçen aydan kayda girmiş belgeler: KDV özeti, mizan ve Ba-Bs dolu görünsün.
  const ok = DocStatus.approved;
  const sale = Direction.sale;
  final lezzet = await add(yilmaz, 3, 'Lezzet Restoran Ltd.', const [VatLine(rate: 1, base: 18000, vat: 180)],
      type: DocType.eInvoice, source: DocSource.manual, direction: sale, status: ok, payment: Payment.credit);
  await add(yilmaz, 1, 'Perakende satışlar (Z raporu)', const [
    VatLine(rate: 1, base: 9200, vat: 92),
    VatLine(rate: 20, base: 2400, vat: 480),
  ], source: DocSource.manual, direction: sale, status: ok, payment: Payment.cash);
  await add(yilmaz, 35, 'Lezzet Restoran Ltd.', const [VatLine(rate: 1, base: 15500, vat: 155)],
      type: DocType.eInvoice, source: DocSource.manual, direction: sale, status: DocStatus.exported, payment: Payment.bank);
  await add(yilmaz, 33, 'Anadolu Un A.Ş.', const [VatLine(rate: 1, base: 22000, vat: 220)],
      type: DocType.eInvoice, source: DocSource.qr, category: Category.goods, status: DocStatus.exported,
      payment: Payment.credit, buyer: yilmazId);
  await add(yilmaz, 31, 'Yıldız Petrol', [v20], category: Category.fuel, status: DocStatus.exported);
  await add(yilmaz, 29, 'Teknik Bilgisayar', const [VatLine(rate: 20, base: 32000, vat: 6400)],
      type: DocType.eInvoice, source: DocSource.qr, category: Category.fixture, status: DocStatus.exported,
      payment: Payment.bank, buyer: yilmazId);
  await s.saveAsset(Asset(id: newId(), companyId: yilmaz, name: 'Dizüstü bilgisayarlar', cost: 32000, date: day(29), life: 4));
  await s.saveAsset(Asset(
    id: newId(),
    companyId: yilmaz,
    name: 'Soğuk hava dolabı',
    cost: 85000,
    date: DateTime(now.year - 1, 3, 10),
    life: 10,
  ));
  // Personel, cari hareketler ve uygulamada kesilmiş fatura.
  await s.saveRecord('employees', newId(), Employee(
    companyId: yilmaz,
    name: 'Mehmet Arslan',
    tckn: '10000000146',
    title: 'Fırın ustası',
    gross: 48000,
    start: DateTime(now.year, now.month - 1, 1),
  ).toMap());
  await s.saveRecord('employees', newId(), Employee(
    companyId: yilmaz,
    name: 'Zeynep Kurt',
    title: 'Kasiyer',
    gross: 33030,
    start: DateTime(now.year, now.month - 1, 16),
  ).toMap());
  await s.saveRecord('moves', newId(), Move(
    companyId: yilmaz,
    kind: MoveKind.collection,
    method: MoveMethod.cheque,
    partyName: lezzet.title,
    partyTaxId: lezzet.partyTaxId,
    date: day(1),
    amount: 10000,
    due: day(-12),
    ref: '0048213 · Ziraat',
  ).toMap());
  await s.saveRecord('moves', newId(), Move(
    companyId: yilmaz,
    kind: MoveKind.collection,
    method: MoveMethod.bank,
    partyName: lezzet.title,
    partyTaxId: lezzet.partyTaxId,
    date: day(0),
    amount: 5000,
    status: PaperStatus.settled,
  ).toMap());
  const items = [
    InvoiceItem(name: 'Tam buğday ekmeği', qty: 120, price: 25, rate: 1),
    InvoiceItem(name: 'Pasta (kutu)', qty: 6, price: 450, rate: 10),
  ];
  final lines = linesOf(items);
  await s.saveDoc(Doc(
    id: newId(),
    companyId: yilmaz,
    direction: sale,
    type: DocType.eArchive,
    status: DocStatus.sent,
    source: DocSource.manual,
    partyName: 'Moda Kafe',
    partyTaxId: _vkn('618204557'),
    partyTaxOffice: 'Kadıköy',
    partyAddress: 'Moda Cd. 12, Kadıköy/İstanbul',
    number: 'MZN${now.year}000000001',
    ettn: uuid4(),
    date: day(0),
    items: items,
    lines: lines,
    total: lines.fold<double>(0, (a, l) => a + l.gross),
    payment: Payment.credit,
    createdAt: day(0),
  ));
  await add(ece, 2, 'Kaya Hukuk Bürosu', const [VatLine(rate: 20, base: 20000, vat: 4000)],
      type: DocType.freelance, source: DocSource.manual, direction: sale, status: ok, payment: Payment.bank);
}
