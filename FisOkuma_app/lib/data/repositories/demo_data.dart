import '../../domain/models/company.dart';
import '../../domain/models/document.dart';
import '../../domain/tax_ids.dart';
import '../services/ledger_store.dart';

/// Son hanesi hesaplanmış geçerli VKN.
String _vkn(String nine) => [for (var i = 0; i < 10; i++) '$nine$i'].firstWhere(isValidVkn);

/// Kontrol kuyruğunda her durumdan örnek olan veri.
Future<void> seedDemo(LedgerStore s, DateTime now) async {
  final yilmazId = _vkn('482915736');
  final yilmaz = await s.saveCompany(Company(name: 'Yılmaz Gıda Ltd.', taxId: yilmazId, hasCar: true));
  final deniz = await s.saveCompany(Company(name: 'Deniz Kırtasiye', taxId: _vkn('305118842'), bookType: BookType.business));
  final ece = await s.saveCompany(Company(name: 'Ece Tasarım', taxId: _vkn('771204593'), bookType: BookType.freelance));
  await s.setSetting('company', '$yilmaz');

  DateTime day(int back) => DateTime(now.year, now.month, now.day - back);
  var n = 0;
  Future<void> add(
    int company,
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
  }) async {
    n++;
    final gross = lines.fold(0.0, (a, l) => a + l.gross);
    await s.saveDoc(Doc(
      companyId: company,
      type: type,
      status: status,
      source: source,
      sellerName: seller,
      sellerTaxId: _vkn('${100000000 + n * 7919}'),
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
    ));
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
}
