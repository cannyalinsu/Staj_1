import 'calendar.dart';
import 'cari.dart';
import 'models/employee.dart';
import 'models/move.dart';
import 'payroll.dart';
import 'models/asset.dart';
import 'models/company.dart';
import 'models/document.dart';
import 'money.dart';
import 'posting.dart';
import 'tax_ids.dart';
import 'tax_rules.dart';

/// Yevmiye defterinin bir satırı.
class JournalLine {
  const JournalLine({required this.date, required this.entry, required this.text, this.docId});
  final DateTime date;
  final Entry entry;
  final String text;
  final String? docId;
}

/// Kayda girmiş belgeler ve yıl sonu amortismanlarından yevmiye.
List<JournalLine> journal({
  required List<Doc> docs,
  required List<Asset> assets,
  required Company company,
  required PostingConfig config,
  required DateTime from,
  required DateTime to,
  List<Employee> employees = const [],
  List<Move> moves = const [],
}) {
  bool inside(DateTime t) => !t.isBefore(from) && !t.isAfter(to);
  final out = <JournalLine>[];
  for (final d in docs) {
    if (!d.status.booked || !inside(d.day)) continue;
    for (final e in suggestEntries(d, company, config: config)) {
      out.add(JournalLine(date: d.day, entry: e, text: '${d.title} · ${d.isSale ? 'Satış' : d.category.label}', docId: d.id));
    }
  }
  for (final a in assets) {
    for (var y = from.year; y <= to.year; y++) {
      final end = DateTime(y, 12, 31);
      if (!inside(end)) continue;
      for (final e in depreciationEntries(a, y)) {
        out.add(JournalLine(date: end, entry: e, text: 'Yıl sonu amortisman'));
      }
    }
  }
  if (employees.isNotEmpty) {
    for (var t = DateTime(from.year, from.month); !t.isAfter(to); t = DateTime(t.year, t.month + 1)) {
      final end = DateTime(t.year, t.month + 1, 0);
      if (!inside(end)) continue;
      for (final e in payrollEntries(payroll(employees, t.year, t.month))) {
        out.add(JournalLine(date: end, entry: e, text: '${monthNames[t.month - 1]} bordrosu'));
      }
    }
  }
  for (final m in moves) {
    for (final (date, entries) in moveEntries(m)) {
      if (!inside(date)) continue;
      for (final e in entries) {
        out.add(JournalLine(date: date, entry: e, text: '${m.partyName} · ${m.kind.label}'));
      }
    }
  }
  out.sort((a, b) => a.date.compareTo(b.date));
  return out;
}

/// Mizan satırı.
class TrialRow {
  TrialRow(this.account);
  final String account;
  double debit = 0;
  double credit = 0;

  String get name => accountNames[account] ?? account;
  double get balance => r2(debit - credit);
}

/// Hesap koduna göre sıralı mizan.
List<TrialRow> trialBalance(List<JournalLine> lines) {
  final rows = <String, TrialRow>{};
  for (final l in lines) {
    final r = rows.putIfAbsent(l.entry.account, () => TrialRow(l.entry.account));
    r.debit = r2(r.debit + l.entry.debit);
    r.credit = r2(r.credit + l.entry.credit);
  }
  return rows.values.toList()..sort((a, b) => a.account.compareTo(b.account));
}

/// Hesap ekstresi (büyük defter): yürüyen bakiyeyle.
List<(JournalLine, double)> ledgerOf(List<JournalLine> lines, String account) {
  var balance = 0.0;
  return [
    for (final l in lines.where((l) => l.entry.account == account))
      (l, balance = r2(balance + l.entry.debit - l.entry.credit)),
  ];
}

/// Basit gelir tablosu. Satılan malın maliyeti dönem sonu stok sayımıyla bulunur; burada yok.
({double sales, double expenses, double kkeg, double profit, double taxable}) incomeStatement(List<TrialRow> rows) {
  double sum(bool Function(String) f, {bool credit = false}) =>
      r2(rows.where((r) => f(r.account)).fold(0.0, (a, r) => a + (credit ? -r.balance : r.balance)));
  final sales = sum((a) => a.startsWith('6') && !a.startsWith('68') && !a.startsWith('69'), credit: true);
  final expenses = sum((a) => a.startsWith('7'));
  final kkeg = sum((a) => a == '689' || a.startsWith('9'));
  final profit = r2(sales - expenses - kkeg);
  return (sales: sales, expenses: expenses, kkeg: kkeg, profit: profit, taxable: r2(profit + kkeg));
}

/// Bilanço grupları (hesap planının ilk hanesi) ve dönem sonucu.
const balanceGroups = {
  '1': 'Dönen varlıklar',
  '2': 'Duran varlıklar',
  '3': 'Kısa vadeli yabancı kaynaklar',
  '4': 'Uzun vadeli yabancı kaynaklar',
  '5': 'Özkaynaklar',
};

({Map<String, double> groups, double assets, double liabilities, double result}) balanceSheet(List<TrialRow> rows) {
  final groups = <String, double>{for (final g in balanceGroups.keys) g: 0};
  var result = 0.0;
  for (final r in rows) {
    final g = r.account[0];
    if (g == '1' || g == '2') {
      groups[g] = r2(groups[g]! + r.balance);
    } else if (g == '3' || g == '4' || g == '5') {
      groups[g] = r2(groups[g]! - r.balance);
    } else {
      result = r2(result - r.balance);
    }
  }
  final assets = r2(groups['1']! + groups['2']!);
  final liabilities = r2(groups['3']! + groups['4']! + groups['5']! + result);
  return (groups: groups, assets: assets, liabilities: liabilities, result: result);
}

/// İşletme / serbest meslek defteri: ay ay gelir ve gider (KDV hariç).
List<({int month, double income, double expense})> bookSummary(List<Doc> docs, int year) => [
  for (var m = 1; m <= 12; m++)
    (
      month: m,
      income: r2(docs
          .where((d) => d.status.booked && d.isSale && d.day.year == year && d.day.month == m)
          .fold(0.0, (a, d) => a + d.baseTotal)),
      expense: r2(docs
          .where((d) => d.status.booked && !d.isSale && d.day.year == year && d.day.month == m)
          .fold(0.0, (a, d) => a + d.baseTotal)),
    ),
];

/// Bir ayın KDV hesabı.
class VatMonth {
  VatMonth(this.year, this.month);
  final int year;
  final int month;
  final Map<int, ({double base, double vat})> calculated = {};
  double deductible = 0;
  double carryIn = 0;

  double get calculatedTotal => r2(calculated.values.fold(0.0, (a, v) => a + v.vat));
  double get net => r2(calculatedTotal - deductible - carryIn);
  double get payable => net > 0 ? net : 0;
  double get carryOut => net < 0 ? -net : 0;
}

/// İlk belgeden [until] ayına kadar ay ay KDV; devreden KDV bir sonraki aya taşınır.
/// [pending] true ise onay bekleyenler de tahmin olarak katılır.
List<VatMonth> vatMonths(List<Doc> docs, DateTime until, {bool pending = false}) {
  final used = docs.where((d) => d.status.booked || (pending && d.status != DocStatus.rejected)).toList();
  if (used.isEmpty) return [VatMonth(until.year, until.month)];
  final first = used.map((d) => d.day).reduce((a, b) => a.isBefore(b) ? a : b);
  final out = <VatMonth>[];
  var carry = 0.0;
  for (var t = DateTime(first.year, first.month); !t.isAfter(DateTime(until.year, until.month)); t = DateTime(t.year, t.month + 1)) {
    final m = VatMonth(t.year, t.month)..carryIn = carry;
    for (final d in used.where((d) => d.day.year == t.year && d.day.month == t.month)) {
      if (d.isSale) {
        for (final l in d.lines) {
          final c = m.calculated[l.rate] ?? (base: 0.0, vat: 0.0);
          m.calculated[l.rate] = (base: r2(c.base + l.base), vat: r2(c.vat + l.vat));
        }
      } else {
        m.deductible = r2(m.deductible + d.vatTotal);
      }
    }
    carry = m.carryOut;
    out.add(m);
  }
  return out;
}

/// Form Ba (alış) / Bs (satış) satırı.
class BabsRow {
  BabsRow(this.sale, this.taxId, this.name);
  final bool sale;
  final String taxId;
  final String name;
  int count = 0;
  double base = 0;
}

/// Aynı kişiyle ayda KDV hariç sınır ve üstü işlemler.
List<BabsRow> babs(List<Doc> docs, int year, int month) {
  final limit = TaxRules.forDate(DateTime(year, month)).babsLimit;
  final rows = <String, BabsRow>{};
  for (final d in docs) {
    final id = d.partyTaxId;
    if (d.status == DocStatus.rejected || d.status == DocStatus.draft) continue;
    if (d.day.year != year || d.day.month != month || id == null || !isValidTaxId(id) || isPlaceholderId(id)) continue;
    final r = rows.putIfAbsent('${d.isSale}:$id', () => BabsRow(d.isSale, id, d.title));
    r.count++;
    r.base = r2(r.base + d.baseTotal);
  }
  return rows.values.where((r) => r.base >= limit).toList()..sort((a, b) => b.base.compareTo(a.base));
}
