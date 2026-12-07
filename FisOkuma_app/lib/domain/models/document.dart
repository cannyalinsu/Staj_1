import '../money.dart';
import 'extra.dart';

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

/// Alış (gider) mı satış (gelir) mı.
enum Direction {
  purchase('Alış'),
  sale('Satış');

  const Direction(this.label);
  final String label;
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

  /// Kayda girmiş sayılır (rapor ve beyan hesapları).
  bool get booked => this == approved || this == exported;
}

/// Bilgi nereden okundu.
enum DocSource {
  qr('Karekoddan okundu'),
  ocr('Yazıdan okundu'),
  manual('Elle girildi'),
  xml("XML'den okundu (imzası denetlenmedi)"),
  pdf("PDF'ten okundu");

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

/// Uygulamada kesilen faturanın kalemi. [price] KDV hariç birim fiyat.
class InvoiceItem {
  const InvoiceItem({required this.name, this.qty = 1, this.unit = 'Adet', required this.price, this.rate = 20});
  final String name;
  final double qty;
  final String unit;
  final double price;
  final int rate;

  double get base => r2(qty * price);
  double get vat => r2(base * rate / 100);

  Map<String, Object> toJson() => {'n': name, 'q': qty, 'u': unit, 'p': price, 'r': rate};
  factory InvoiceItem.fromJson(Map<String, dynamic> m) => InvoiceItem(
    name: m['n'] as String? ?? '',
    qty: (m['q'] as num?)?.toDouble() ?? 1,
    unit: m['u'] as String? ?? 'Adet',
    price: (m['p'] as num?)?.toDouble() ?? 0,
    rate: (m['r'] as num?)?.toInt() ?? 20,
  );
}

/// Kalemlerden oran başına matrah/KDV.
List<VatLine> linesOf(List<InvoiceItem> items) {
  final by = <int, (double, double)>{};
  for (final i in items) {
    final c = by[i.rate] ?? (0.0, 0.0);
    by[i.rate] = (r2(c.$1 + i.base), r2(c.$2 + i.vat));
  }
  return [for (final e in by.entries) VatLine(rate: e.key, base: e.value.$1, vat: e.value.$2)]..sort((a, b) => b.rate.compareTo(a.rate));
}

/// Fiş ya da fatura (alış ya da satış).
class Doc {
  const Doc({
    this.id,
    required this.companyId,
    this.direction = Direction.purchase,
    this.type = DocType.receipt,
    this.status = DocStatus.draft,
    this.source = DocSource.manual,
    this.partyName,
    this.partyTaxId,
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
    this.hasImage = false,
    this.note,
    this.uncertain = const {},
    this.items = const [],
    this.partyAddress = '',
    this.partyTaxOffice = '',
    required this.createdAt,
    this.extra = const {},
  });

  /// Bu sürümün tanımadığı alanlar (bkz. [unknownFields]).
  final Map<String, Object?> extra;

  final String? id;
  final String companyId;
  final Direction direction;
  final DocType type;
  final DocStatus status;
  final DocSource source;

  /// Karşı taraf: alışta satıcı, satışta müşteri.
  final String? partyName;
  final String? partyTaxId;

  /// Alış belgesinde yazan alıcı (bizim firma olmalı).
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

  /// Bu telefondaki görüntü dosyası (başka cihazda olmayabilir).
  final String? imagePath;

  /// Görüntü bulutta da var.
  final bool hasImage;

  /// Müşavirin sorusu ya da notu.
  final String? note;

  /// Okumada emin olunmayan alanlar: seller, taxId, date, number, total, lines.
  final Set<String> uncertain;

  /// Uygulamada kesilen faturanın kalemleri ve alıcı adresi (okunan belgelerde boş).
  final List<InvoiceItem> items;
  final String partyAddress;
  final String partyTaxOffice;
  final DateTime createdAt;

  /// Bu uygulamada kesildi (UBL ve PDF üretilebilir).
  bool get issued => isSale && items.isNotEmpty;

  bool get isSale => direction == Direction.sale;
  double get vatTotal => r2(lines.fold(0, (a, l) => a + l.vat));
  double get baseTotal => r2(lines.fold(0, (a, l) => a + l.base));
  DateTime get day => date ?? createdAt;
  String get title => partyName?.trim().isNotEmpty == true ? partyName! : (isSale ? 'Satış' : type.label);

  Doc copyWith({
    String? id,
    String? companyId,
    Direction? direction,
    DocType? type,
    DocStatus? status,
    DocSource? source,
    String? Function()? partyName,
    String? Function()? partyTaxId,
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
    bool? hasImage,
    String? Function()? note,
    Set<String>? uncertain,
    List<InvoiceItem>? items,
    String? partyAddress,
    String? partyTaxOffice,
  }) => Doc(
    extra: extra,
    id: id ?? this.id,
    companyId: companyId ?? this.companyId,
    direction: direction ?? this.direction,
    type: type ?? this.type,
    status: status ?? this.status,
    source: source ?? this.source,
    partyName: partyName != null ? partyName() : this.partyName,
    partyTaxId: partyTaxId != null ? partyTaxId() : this.partyTaxId,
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
    hasImage: hasImage ?? this.hasImage,
    note: note != null ? note() : this.note,
    uncertain: uncertain ?? this.uncertain,
    items: items ?? this.items,
    partyAddress: partyAddress ?? this.partyAddress,
    partyTaxOffice: partyTaxOffice ?? this.partyTaxOffice,
    createdAt: createdAt,
  );

  /// Depolama biçimi (sqlite ve Firestore aynı alanları kullanır).
  Map<String, Object?> toMap() => {
    ...extra,
    'companyId': companyId,
    'direction': direction.name,
    'type': type.name,
    'status': status.name,
    'source': source.name,
    'partyName': partyName,
    'partyTaxId': partyTaxId,
    'buyerTaxId': buyerTaxId,
    'number': number,
    'zNo': zNo,
    'ettn': ettn,
    'date': date?.millisecondsSinceEpoch,
    'lines': [for (final l in lines) l.toJson()],
    'total': total,
    'payment': payment.name,
    'category': category.name,
    'imagePath': imagePath,
    'hasImage': hasImage,
    'note': note,
    'uncertain': uncertain.toList(),
    if (items.isNotEmpty) 'items': [for (final i in items) i.toJson()],
    if (partyAddress.isNotEmpty) 'partyAddress': partyAddress,
    if (partyTaxOffice.isNotEmpty) 'partyTaxOffice': partyTaxOffice,
    'createdAt': createdAt.millisecondsSinceEpoch,
  };

  factory Doc.fromMap(String id, Map<String, Object?> m) {
    DateTime? ms(Object? v) => v == null ? null : DateTime.fromMillisecondsSinceEpoch((v as num).toInt());
    T pick<T extends Enum>(List<T> values, Object? name, T fallback) =>
        values.where((v) => v.name == name).firstOrNull ?? fallback;
    return Doc(
      extra: unknownFields(m, _keys),
      id: id,
      companyId: m['companyId'] as String,
      direction: pick(Direction.values, m['direction'], Direction.purchase),
      type: pick(DocType.values, m['type'], DocType.other),
      status: pick(DocStatus.values, m['status'], DocStatus.draft),
      source: pick(DocSource.values, m['source'], DocSource.manual),
      partyName: m['partyName'] as String?,
      partyTaxId: m['partyTaxId'] as String?,
      buyerTaxId: m['buyerTaxId'] as String?,
      number: m['number'] as String?,
      zNo: m['zNo'] as String?,
      ettn: m['ettn'] as String?,
      date: ms(m['date']),
      lines: [for (final l in (m['lines'] as List? ?? const [])) VatLine.fromJson(Map<String, dynamic>.from(l as Map))],
      total: (m['total'] as num?)?.toDouble(),
      payment: pick(Payment.values, m['payment'], Payment.cash),
      category: pick(Category.values, m['category'], Category.other),
      imagePath: m['imagePath'] as String?,
      hasImage: m['hasImage'] == true,
      note: m['note'] as String?,
      uncertain: {for (final u in (m['uncertain'] as List? ?? const [])) u as String},
      items: [for (final i in (m['items'] as List? ?? const [])) InvoiceItem.fromJson(Map<String, dynamic>.from(i as Map))],
      partyAddress: m['partyAddress'] as String? ?? '',
      partyTaxOffice: m['partyTaxOffice'] as String? ?? '',
      createdAt: ms(m['createdAt']) ?? DateTime.now(),
    );
  }
}

const _keys = {'items', 'partyAddress', 'partyTaxOffice', 'companyId', 'direction', 'type', 'status', 'source', 'partyName', 'partyTaxId', 'buyerTaxId', 'number', 'zNo', 'ettn', 'date', 'lines', 'total', 'payment', 'category', 'imagePath', 'hasImage', 'note', 'uncertain', 'createdAt'};
