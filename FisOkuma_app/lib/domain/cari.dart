import 'models/company.dart';
import 'models/document.dart';
import 'models/move.dart';
import 'money.dart';
import 'posting.dart';

/// Cari ekstre satırı. [amount] artı: karşı taraf bize borçlandı; eksi: biz ona borçlandık.
class CariLine {
  const CariLine(this.date, this.text, this.amount, {this.docId, this.move});
  final DateTime date;
  final String text;
  final double amount;
  final String? docId;
  final Move? move;
}

/// Müşteri ya da satıcı hesabı.
class CariAccount {
  CariAccount(this.key, this.name, this.taxId);
  final String key;
  String name;
  String? taxId;
  final lines = <CariLine>[];

  /// Artı: alacağımız (müşteri borçlu). Eksi: borcumuz (satıcıya).
  double get balance => r2(lines.fold(0.0, (a, l) => a + l.amount));
  DateTime get last => lines.map((l) => l.date).reduce((a, b) => a.isAfter(b) ? a : b);
}

/// Vadeli belgeler ve tahsilat/ödemelerden cari hesaplar. Reddedilen ve taslak belge sayılmaz.
/// Tutar yevmiye kaydının 120/320 satırından alınır (stopajlı makbuzda net tutar), mizanla aynı kalır.
List<CariAccount> cariAccounts(List<Doc> docs, List<Move> moves, Company company, {PostingConfig config = const PostingConfig()}) {
  final out = <String, CariAccount>{};
  CariAccount acc(String? taxId, String name) {
    final a = out.putIfAbsent(partyKeyOf(taxId, name), () => CariAccount(partyKeyOf(taxId, name), name, taxId));
    if (a.taxId == null && taxId != null) a.taxId = taxId;
    return a;
  }

  for (final d in docs) {
    if (d.payment != Payment.credit || d.status == DocStatus.rejected || d.status == DocStatus.draft) continue;
    final entries = suggestEntries(d, company, config: config);
    final double amount = entries.isNotEmpty
        ? entries.where((e) => e.account == '120' || e.account == '320').fold(0.0, (a, e) => a + e.debit - e.credit)
        : (d.isSale ? 1 : -1) * (d.total ?? 0);
    if (amount == 0) continue;
    acc(d.partyTaxId, d.title).lines.add(CariLine(
      d.day,
      '${d.isSale ? 'Satış' : 'Alış'} ${d.number ?? ''}'.trim(),
      r2(amount),
      docId: d.id,
    ));
  }
  for (final m in moves) {
    // Karşılıksız çıkan çek/senet tahsilatı geri alınır.
    if (m.status == PaperStatus.bounced) continue;
    final text = '${m.kind.label} · ${m.method.label}${m.ref.isEmpty ? '' : ' ${m.ref}'}';
    acc(m.partyTaxId, m.partyName).lines.add(CariLine(m.date, text, m.incoming ? -m.amount : m.amount, move: m));
  }
  for (final a in out.values) {
    a.lines.sort((x, y) => x.date.compareTo(y.date));
  }
  return out.values.toList()..sort((a, b) => b.balance.abs().compareTo(a.balance.abs()));
}

String _cashAccount(MoveMethod m, bool incoming) => switch (m) {
  MoveMethod.cash => '100',
  MoveMethod.bank => '102',
  MoveMethod.cheque => incoming ? '101' : '103',
  MoveMethod.note => incoming ? '121' : '321',
};

/// Hareketin kayıtları: (tarih, satırlar). Çek/senet kapanınca ya da karşılıksız çıkınca ikinci kayıt.
List<(DateTime, List<Entry>)> moveEntries(Move m) {
  final paper = _cashAccount(m.method, m.incoming);
  final out = <(DateTime, List<Entry>)>[
    (
      m.date,
      m.incoming
          ? [Entry(paper, debit: m.amount), Entry('120', credit: m.amount, note: m.partyName)]
          : [Entry('320', debit: m.amount, note: m.partyName), Entry(paper, credit: m.amount)],
    ),
  ];
  final at = m.settledAt;
  if (m.method.paper && at != null) {
    if (m.status == PaperStatus.settled) {
      out.add((
        at,
        m.incoming
            ? [Entry('102', debit: m.amount), Entry(paper, credit: m.amount, note: '${m.method.label} tahsil')]
            : [Entry(paper, debit: m.amount, note: '${m.method.label} ödendi'), Entry('102', credit: m.amount)],
      ));
    } else if (m.status == PaperStatus.bounced && m.incoming) {
      out.add((at, [Entry('120', debit: m.amount, note: 'Karşılıksız ${m.method.label.toLowerCase()}'), Entry(paper, credit: m.amount)]));
    }
  }
  return out;
}
