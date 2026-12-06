import 'models/document.dart';

/// Okunan alanlar; [uncertain] emin olunmayanlar.
class ReadResult {
  const ReadResult({
    this.type = DocType.receipt,
    required this.source,
    this.partyName,
    this.partyTaxId,
    this.buyerTaxId,
    this.number,
    this.zNo,
    this.ettn,
    this.date,
    this.lines = const [],
    this.total,
    this.payment,
    this.category,
    this.uncertain = const {},
  });

  final DocType type;
  final DocSource source;
  final String? partyName;
  final String? partyTaxId;
  final String? buyerTaxId;
  final String? number;
  final String? zNo;
  final String? ettn;
  final DateTime? date;
  final List<VatLine> lines;
  final double? total;
  final Payment? payment;
  final Category? category;
  final Set<String> uncertain;

  Doc toDoc({required String companyId, String? imagePath, DateTime? now}) => Doc(
    companyId: companyId,
    type: type,
    source: source,
    partyName: partyName,
    partyTaxId: partyTaxId,
    buyerTaxId: buyerTaxId,
    number: number,
    zNo: zNo,
    ettn: ettn,
    date: date,
    lines: lines,
    total: total,
    payment: payment ?? Payment.cash,
    category: category ?? Category.other,
    imagePath: imagePath,
    uncertain: uncertain,
    createdAt: now ?? DateTime.now(),
  );
}

/// Aynı belgenin ikinci okumasıyla karşılaştırır: iki okumada farklı çıkan alan "kontrol et" olur.
/// ML Kit aynı fişin farklı kodlanmış kopyasında rakamı değiştirebiliyor (10.09 → 19.09); tek okumada
/// iki tarih de geçerli göründüğü için ayrıştırıcı bunu yakalayamaz. Değerler [first]'ten gelir, yalnız işaret eklenir.
ReadResult crossCheck(ReadResult first, ReadResult second) {
  final u = {
    ...first.uncertain,
    if (first.date != second.date) 'date',
    if (first.total != second.total) 'total',
    if (first.partyTaxId != second.partyTaxId) 'taxId',
    if (first.number != second.number) 'number',
  };
  if (u.length == first.uncertain.length) return first;
  return ReadResult(
    type: first.type,
    source: first.source,
    partyName: first.partyName,
    partyTaxId: first.partyTaxId,
    buyerTaxId: first.buyerTaxId,
    number: first.number,
    zNo: first.zNo,
    ettn: first.ettn,
    date: first.date,
    lines: first.lines,
    total: first.total,
    payment: first.payment,
    category: first.category,
    uncertain: u,
  );
}
