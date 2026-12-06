import '../money.dart';

/// Belge türü. [badge] listelerdeki harf rozeti.
enum DocType {
  receipt('Ö', 'Yazar kasa fişi'),
  eInvoice('F', 'e-Fatura'),
  eArchive('E', 'e-Arşiv fatura'),
  invoice('F', 'Fatura'),
  freelance('S', 'Serbest meslek makbuzu'),
  other('B', 'Diğer belge');

  const DocType(this.badge, this.label);
  final String badge;
  final String label;

  bool get isInvoice => this == eInvoice || this == eArchive || this == invoice;
}

enum DocStatus {
  draft('Taslak'),
  sent('Gönderildi'),
  approved('Onaylandı'),
  question('Soru var'),
  rejected('Reddedildi'),
  exported('Aktarıldı');

  const DocStatus(this.label);
  final String label;

  /// Müşavirin kuyruğunda mı.
  bool get inQueue => this == sent;
}

/// Bilgi nereden okundu.
enum DocSource {
  qr('Karekoddan okundu'),
  ocr('Yazıdan okundu'),
  manual('Elle girildi');

  const DocSource(this.label);
  final String label;
}

enum Payment {
  cash('Nakit'),
  card('Kart'),
  bank('Banka'),
  credit('Vadeli');

  const Payment(this.label);
  final String label;
}

/// Gider türü ve varsayılan hesabı (MUHASEBE_BILGI.md §7).
enum Category {
  fuel('Akaryakıt', '770', car: true),
  transport('Ulaşım, otopark', '770', car: true),
  food('Yemek', '770'),
  market('Market, mutfak', '770'),
  office('Kırtasiye, ofis', '770'),
  utility('Elektrik, su, iletişim', '770'),
  rent('Kira', '770'),
  cargo('Kargo', '760'),
  service('Hizmet alımı', '770'),
  goods('Ticari mal', '153'),
  fixture('Demirbaş', '255'),
  other('Diğer', '770');

  const Category(this.label, this.account, {this.car = false});
  final String label;
  final String account;

  /// Binek araçla ilgili gider (%70 kuralı adayı).
  final bool car;
}

/// Bir KDV oranındaki matrah ve vergi.
class VatLine {
  const VatLine({required this.rate, required this.base, required this.vat});

  /// KDV dahil tutardan.
  factory VatLine.fromGross(int rate, double gross) {
    final vat = r2(gross * rate / (100 + rate));
    return VatLine(rate: rate, base: r2(gross - vat), vat: vat);
  }

  final int rate;
  final double base;
  final double vat;

  double get gross => r2(base + vat);

  Map<String, Object> toJson() => {'r': rate, 'b': base, 'v': vat};
  factory VatLine.fromJson(Map<String, dynamic> m) => VatLine(
    rate: (m['r'] as num).toInt(),
    base: (m['b'] as num).toDouble(),
    vat: (m['v'] as num).toDouble(),
  );
}

/// Fiş ya da fatura.
class Doc {
  const Doc({
    this.id,
    required this.companyId,
    this.type = DocType.receipt,
    this.status = DocStatus.draft,
    this.source = DocSource.manual,
    this.sellerName,
    this.sellerTaxId,
    this.buyerTaxId,
    this.number,
    this.zNo,
    this.ettn,
    this.date,
    this.lines = const [],
    this.total,
    this.payment = Payment.cash,
    this.category = Category.other,
    this.imagePath,
    this.note,
    this.uncertain = const {},
    required this.createdAt,
  });

  final int? id;
  final int companyId;
  final DocType type;
  final DocStatus status;
  final DocSource source;
  final String? sellerName;
  final String? sellerTaxId;
  final String? buyerTaxId;

  /// Fiş no ya da fatura no.
  final String? number;
  final String? zNo;
  final String? ettn;
  final DateTime? date;
  final List<VatLine> lines;
  final double? total;
  final Payment payment;
  final Category category;
  final String? imagePath;

  /// Müşavirin sorusu ya da notu.
  final String? note;

  /// Okumada emin olunmayan alanlar: seller, taxId, date, number, total, lines.
  final Set<String> uncertain;
  final DateTime createdAt;

  double get vatTotal => r2(lines.fold(0, (a, l) => a + l.vat));
  double get baseTotal => r2(lines.fold(0, (a, l) => a + l.base));
  String get title => sellerName?.trim().isNotEmpty == true ? sellerName! : type.label;

  Doc copyWith({
    int? id,
    int? companyId,
    DocType? type,
    DocStatus? status,
    DocSource? source,
    String? Function()? sellerName,
    String? Function()? sellerTaxId,
    String? Function()? buyerTaxId,
    String? Function()? number,
    String? Function()? zNo,
    String? Function()? ettn,
    DateTime? Function()? date,
    List<VatLine>? lines,
    double? Function()? total,
    Payment? payment,
    Category? category,
    String? Function()? imagePath,
    String? Function()? note,
    Set<String>? uncertain,
  }) => Doc(
    id: id ?? this.id,
    companyId: companyId ?? this.companyId,
    type: type ?? this.type,
    status: status ?? this.status,
    source: source ?? this.source,
    sellerName: sellerName != null ? sellerName() : this.sellerName,
    sellerTaxId: sellerTaxId != null ? sellerTaxId() : this.sellerTaxId,
    buyerTaxId: buyerTaxId != null ? buyerTaxId() : this.buyerTaxId,
    number: number != null ? number() : this.number,
    zNo: zNo != null ? zNo() : this.zNo,
    ettn: ettn != null ? ettn() : this.ettn,
    date: date != null ? date() : this.date,
    lines: lines ?? this.lines,
    total: total != null ? total() : this.total,
    payment: payment ?? this.payment,
    category: category ?? this.category,
    imagePath: imagePath != null ? imagePath() : this.imagePath,
    note: note != null ? note() : this.note,
    uncertain: uncertain ?? this.uncertain,
    createdAt: createdAt,
  );
}
