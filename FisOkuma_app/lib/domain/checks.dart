import 'models/company.dart';
import 'models/document.dart';
import 'money.dart';
import 'tax_ids.dart';
import 'tax_rules.dart';

enum Level { error, warning, info }

class Issue {
  const Issue(this.level, this.text);
  final Level level;
  final String text;
}

/// Mükerrer anahtarı: ETTN ya da VKN + no + tarih.
String? dupKey(Doc d) {
  if (d.ettn?.isNotEmpty == true) return 'e:${d.ettn!.toLowerCase()}';
  if (d.partyTaxId == null || d.number == null || d.date == null) return null;
  final dt = d.date!;
  return 'n:${d.partyTaxId}:${d.number}:${dt.year}-${dt.month}-${dt.day}:${d.zNo ?? ''}';
}

/// Belgeyi kurallara göre denetler; en ağır sorun önce gelir.
List<Issue> checkDoc(Doc d, {required Company company, Iterable<Doc> others = const [], DateTime? now}) {
  final rules = TaxRules.forDate(d.date);
  final out = <Issue>[];
  final today = now ?? DateTime.now();

  if (d.total == null) out.add(const Issue(Level.error, 'Toplam okunamadı'));
  if (d.date == null) {
    out.add(const Issue(Level.error, 'Tarih yok'));
  } else if (d.date!.isAfter(DateTime(today.year, today.month, today.day + 1))) {
    out.add(const Issue(Level.error, 'Tarih ileri bir gün'));
  }

  final seller = d.partyTaxId;
  final who = d.isSale ? 'Müşteri' : 'Satıcı';
  if (seller == null || seller.isEmpty) {
    if (!d.isSale) out.add(Issue(Level.warning, '$who vergi no yok'));
  } else if (isPlaceholderId(seller)) {
    out.add(Issue(Level.info, '$who vergi no genel'));
  } else if (!isValidTaxId(seller)) {
    out.add(const Issue(Level.error, 'Vergi no geçersiz'));
  }

  final buyer = d.buyerTaxId;
  if (!d.isSale && buyer != null && buyer.isNotEmpty && !isPlaceholderId(buyer) && buyer != company.taxId) {
    out.add(const Issue(Level.error, 'Alıcı başka firma'));
  }

  if (d.lines.isEmpty) {
    out.add(const Issue(Level.warning, 'KDV ayrımı yok'));
  } else if (d.total != null) {
    final sum = d.lines.fold(0.0, (a, l) => a + l.gross);
    final net = d.type == DocType.freelance ? null : sum;
    if (net != null && !near(r2(net), d.total!)) out.add(const Issue(Level.error, 'Toplam tutmuyor'));
  }
  for (final l in d.lines) {
    if (!rules.vatRates.contains(l.rate)) {
      out.add(Issue(Level.warning, 'Eski ya da geçersiz oran %${l.rate}'));
    }
  }

  if (!d.isSale && d.type == DocType.receipt && d.total != null && d.total! > rules.invoiceLimit) {
    out.add(Issue(Level.warning, '${tl(rules.invoiceLimit, symbol: true).replaceAll(',00', '')} üstü fatura olmalı'));
  }

  final key = dupKey(d);
  if (key != null && others.any((o) => o.id != d.id && dupKey(o) == key)) {
    out.add(const Issue(Level.error, 'Mükerrer olabilir'));
  }

  if (!d.isSale && d.category.car && company.hasCar) {
    out.add(Issue(Level.warning, 'Binek araç · %${(rules.carExpenseRatio * 100).round()} gider'));
  }
  if (d.type == DocType.freelance && !d.isSale) out.add(const Issue(Level.info, 'Stopaj %20'));
  if (!d.isSale && d.category == Category.fixture && d.baseTotal <= rules.fixtureLimit) {
    out.add(const Issue(Level.info, 'Doğrudan gider yazılabilir'));
  }

  out.sort((a, b) => a.level.index.compareTo(b.level.index));
  return out;
}

/// Listede gösterilecek tek satırlık neden.
(Level, String) headline(Doc d, List<Issue> issues) {
  if (issues.isNotEmpty && issues.first.level != Level.info) return (issues.first.level, issues.first.text);
  if (issues.isNotEmpty) return (Level.info, issues.first.text);
  if (d.lines.length > 1) return (Level.info, '${_count(d.lines.length)} KDV oranı ayrıldı');
  return (Level.info, d.source.label);
}

String _count(int n) => const {2: 'İki', 3: 'Üç', 4: 'Dört'}[n] ?? '$n';
