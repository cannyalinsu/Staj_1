import 'extra.dart';

/// Cari hareket: müşteriden tahsilat ya da satıcıya ödeme.
enum MoveKind {
  collection('Tahsilat'),
  payment('Ödeme');

  const MoveKind(this.label);
  final String label;
}

enum MoveMethod {
  cash('Nakit'),
  bank('Banka'),
  cheque('Çek'),
  note('Senet');

  const MoveMethod(this.label);
  final String label;

  /// Vadeli kâğıt (portföy takibi gerekir).
  bool get paper => this == cheque || this == note;
}

/// Çek/senedin durumu. Nakit ve bankada her zaman [settled].
enum PaperStatus {
  open('Portföyde'),
  settled('Kapandı'),
  bounced('Karşılıksız');

  const PaperStatus(this.label);
  final String label;
}

class Move {
  const Move({
    this.id,
    required this.companyId,
    required this.kind,
    this.method = MoveMethod.bank,
    required this.partyName,
    this.partyTaxId,
    required this.date,
    required this.amount,
    this.due,
    this.ref = '',
    this.status = PaperStatus.open,
    this.settledAt,
    this.note = '',
    this.extra = const {},
  });

  /// Bu sürümün tanımadığı alanlar (bkz. [unknownFields]).
  final Map<String, Object?> extra;

  final String? id;
  final String companyId;
  final MoveKind kind;
  final MoveMethod method;
  final String partyName;
  final String? partyTaxId;
  final DateTime date;
  final double amount;

  /// Çek/senet vadesi.
  final DateTime? due;

  /// Çek ya da senet no, banka.
  final String ref;
  final PaperStatus status;

  /// Tahsil/ödeme ya da karşılıksız çıkma tarihi.
  final DateTime? settledAt;
  final String note;

  bool get incoming => kind == MoveKind.collection;

  /// Cari anahtarı: vergi no varsa o, yoksa ad.
  String get partyKey => partyKeyOf(partyTaxId, partyName);

  /// Durum adı yöne göre.
  String get statusLabel => switch (status) {
    PaperStatus.open => incoming ? 'Portföyde' : 'Ödenecek',
    PaperStatus.settled => incoming ? 'Tahsil edildi' : 'Ödendi',
    PaperStatus.bounced => 'Karşılıksız',
  };

  Move copyWith({String? id, PaperStatus? status, DateTime? Function()? settledAt}) => Move(
    extra: extra,
    id: id ?? this.id,
    companyId: companyId,
    kind: kind,
    method: method,
    partyName: partyName,
    partyTaxId: partyTaxId,
    date: date,
    amount: amount,
    due: due,
    ref: ref,
    status: status ?? this.status,
    settledAt: settledAt != null ? settledAt() : this.settledAt,
    note: note,
  );

  Map<String, Object?> toMap() => {
    ...extra,
    'companyId': companyId,
    'kind': kind.name,
    'method': method.name,
    'partyName': partyName,
    'partyTaxId': partyTaxId,
    'date': date.millisecondsSinceEpoch,
    'amount': amount,
    'due': due?.millisecondsSinceEpoch,
    'ref': ref,
    'status': status.name,
    'settledAt': settledAt?.millisecondsSinceEpoch,
    'note': note,
  };

  factory Move.fromMap(String id, Map<String, Object?> m) {
    DateTime? ms(Object? v) => v == null ? null : DateTime.fromMillisecondsSinceEpoch((v as num).toInt());
    T pick<T extends Enum>(List<T> values, Object? name, T fallback) =>
        values.where((v) => v.name == name).firstOrNull ?? fallback;
    return Move(
      extra: unknownFields(m, _keys),
      id: id,
      companyId: m['companyId'] as String,
      kind: pick(MoveKind.values, m['kind'], MoveKind.collection),
      method: pick(MoveMethod.values, m['method'], MoveMethod.bank),
      partyName: m['partyName'] as String? ?? '',
      partyTaxId: m['partyTaxId'] as String?,
      date: ms(m['date'])!,
      amount: (m['amount'] as num?)?.toDouble() ?? 0,
      due: ms(m['due']),
      ref: m['ref'] as String? ?? '',
      status: pick(PaperStatus.values, m['status'], PaperStatus.open),
      settledAt: ms(m['settledAt']),
      note: m['note'] as String? ?? '',
    );
  }
}

String partyKeyOf(String? taxId, String? name) =>
    taxId != null && taxId.trim().isNotEmpty ? taxId.trim() : (name ?? '').trim().toLowerCase();

const _keys = {'companyId', 'kind', 'method', 'partyName', 'partyTaxId', 'date', 'amount', 'due', 'ref', 'status', 'settledAt', 'note'};
