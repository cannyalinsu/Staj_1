import 'models/asset.dart';
import 'models/company.dart';
import 'models/document.dart';
import 'money.dart';
import 'tax_rules.dart';

const accountNames = {
  '100': 'Kasa',
  '101': 'Alınan çekler',
  '102': 'Bankalar',
  '103': 'Verilen çekler ve ödeme emirleri (-)',
  '108': 'Diğer hazır değerler (kart)',
  '120': 'Alıcılar',
  '121': 'Alacak senetleri',
  '153': 'Ticari mallar',
  '191': 'İndirilecek KDV',
  '193': 'Peşin ödenen vergiler',
  '255': 'Demirbaşlar',
  '257': 'Birikmiş amortismanlar',
  '300': 'Banka kredileri (kart)',
  '309': 'Diğer mali borçlar (kart)',
  '320': 'Satıcılar',
  '321': 'Borç senetleri',
  '335': 'Personele borçlar',
  '360': 'Ödenecek vergi ve fonlar',
  '361': 'Ödenecek sosyal güvenlik kesintileri',
  '391': 'Hesaplanan KDV',
  '600': 'Yurt içi satışlar',
  '689': 'Diğer olağandışı giderler (KKEG)',
  '760': 'Pazarlama satış dağıtım giderleri',
  '770': 'Genel yönetim giderleri',
  '900': 'KKEG (nazım)',
};

/// Yevmiye satırı önerisi.
class Entry {
  const Entry(this.account, {this.debit = 0, this.credit = 0, this.note});
  final String account;
  final double debit;
  final double credit;
  final String? note;

  String get name => accountNames[account] ?? account;
}

/// Kayıt ayarları (müşavir değiştirebilir).
class PostingConfig {
  const PostingConfig({this.kkegAccount = '689', this.cardAccount = '309'});
  final String kkegAccount;
  final String cardAccount;
}

String paymentAccount(Payment p, PostingConfig c, {bool sale = false}) => switch (p) {
  Payment.cash => '100',
  Payment.card => sale ? '108' : c.cardAccount,
  Payment.bank => '102',
  Payment.credit => sale ? '120' : '320',
};

/// Önerilen yevmiye kaydı. KDV ayrımı yoksa boş döner.
List<Entry> suggestEntries(Doc d, Company company, {PostingConfig config = const PostingConfig()}) {
  if (d.lines.isEmpty) return const [];
  return d.isSale ? _sale(d, company, config) : _purchase(d, company, config);
}

List<Entry> _purchase(Doc d, Company company, PostingConfig config) {
  final rules = TaxRules.forDate(d.date);
  final base = d.baseTotal;
  final vat = d.vatTotal;

  var expense = d.category.account;
  if (d.category == Category.fixture && base <= rules.fixtureLimit) expense = '770';

  final out = <Entry>[];
  if (d.category.car && company.hasCar) {
    final allowed = r2(base * rules.carExpenseRatio);
    final pct = (rules.carExpenseRatio * 100).round();
    out.add(Entry(expense, debit: allowed, note: '%$pct gider'));
    out.add(Entry(config.kkegAccount, debit: r2(base - allowed), note: '%${100 - pct}'));
  } else {
    out.add(Entry(expense, debit: base));
  }
  if (vat > 0) out.add(Entry('191', debit: vat));

  var payable = r2(base + vat);
  if (d.type == DocType.freelance) {
    final stopaj = r2(base * 0.20);
    out.add(Entry('360', credit: stopaj, note: 'Stopaj %20'));
    payable = r2(payable - stopaj);
  }
  out.add(Entry(paymentAccount(d.payment, config), credit: payable));
  return out;
}

/// Satış: tahsilat / 600 / 391. Serbest meslek makbuzunda alıcı %20 stopajı keser (193).
List<Entry> _sale(Doc d, Company company, PostingConfig config) {
  final base = d.baseTotal;
  final vat = d.vatTotal;
  var received = r2(base + vat);
  final out = <Entry>[];
  final withheld = d.type == DocType.freelance && (d.partyTaxId?.length ?? 0) == 10;
  if (withheld) {
    final stopaj = r2(base * 0.20);
    out.add(Entry('193', debit: stopaj, note: 'Kesilen stopaj %20'));
    received = r2(received - stopaj);
  }
  out.insert(0, Entry(paymentAccount(d.payment, config, sale: true), debit: received));
  out.add(Entry('600', credit: base));
  if (vat > 0) out.add(Entry('391', credit: vat));
  return out;
}

/// [year] için demirbaş amortisman kaydı (770 / 257).
List<Entry> depreciationEntries(Asset a, int year) {
  final amount = a.schedule().where((s) => s.$1 == year).fold(0.0, (x, s) => x + s.$2);
  if (amount <= 0) return const [];
  return [
    Entry('770', debit: r2(amount), note: 'Amortisman ${a.name}'),
    Entry('257', credit: r2(amount), note: a.name),
  ];
}
