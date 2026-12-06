import 'models/document.dart';

/// Okunan alanlar; [uncertain] emin olunmayanlar.
class ReadResult {
  const ReadResult({
    this.type = DocType.receipt,
    required this.source,
    this.sellerName,
    this.sellerTaxId,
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
  final String? sellerName;
  final String? sellerTaxId;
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

  Doc toDoc({required int companyId, String? imagePath, DateTime? now}) => Doc(
    companyId: companyId,
    type: type,
    source: source,
    sellerName: sellerName,
    sellerTaxId: sellerTaxId,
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
