import 'calendar.dart';
import 'models/company.dart';
import 'models/document.dart';
import 'money.dart';
import 'payroll.dart';
import 'posting.dart';
import 'reports.dart';

/// Beyanname taslağının bir satırı: tutar ya da sayı.
class ReturnRow {
  const ReturnRow(this.label, {this.amount, this.count, this.strong = false});
  final String label;
  final double? amount;
  final int? count;
  final bool strong;
}

class ReturnSection {
  const ReturnSection(this.title, this.rows);
  final String title;
  final List<ReturnRow> rows;
}

/// Doldurulmuş taslak. Gönderilmez; müşavir e-Beyanname'ye aktarır.
class ReturnDraft {
  const ReturnDraft(this.title, this.period, this.due, this.sections, {required this.payable});
  final String title;
  final String period;
  final DateTime due;
  final List<ReturnSection> sections;
  final double payable;

  /// Paylaşmak için düz metin.
  String asText(String company, String Function(double) money) {
    final b = StringBuffer('$title\n$company · $period\nSon gün: ${due.day}.${due.month}.${due.year}\n');
    for (final s in sections) {
      b.writeln('\n${s.title}');
      for (final r in s.rows) {
        final v = r.amount != null ? money(r.amount!) : '${r.count ?? ''}';
        b.writeln('  ${r.label}: $v');
      }
    }
    b.writeln('\nTaslaktır; müşavir kontrol edip e-Beyanname ile verir.');
    return b.toString();
  }
}

String _period(int year, int month) => '${monthNames[month - 1]} $year';

/// KDV-1 taslağı. [pending] true ise onay bekleyenler de sayılır.
ReturnDraft kdvReturn(List<Doc> docs, int year, int month, {bool pending = false}) {
  final all = vatMonths(docs, DateTime(year, month), pending: pending);
  final m = all.where((x) => x.year == year && x.month == month).firstOrNull ?? VatMonth(year, month);
  final rates = m.calculated.keys.toList()..sort((a, b) => b.compareTo(a));
  final base = r2(m.calculated.values.fold(0.0, (a, v) => a + v.base));
  return ReturnDraft(
    'KDV Beyannamesi (KDV-1) taslağı',
    _period(year, month),
    workday(DateTime(year, month + 1, 28)),
    [
      ReturnSection('MATRAH', [
        for (final r in rates) ReturnRow('Teslim ve hizmetler %$r · matrah', amount: m.calculated[r]!.base),
        for (final r in rates) ReturnRow('Hesaplanan KDV %$r', amount: m.calculated[r]!.vat),
        ReturnRow('Matrah toplamı', amount: base),
        ReturnRow('Hesaplanan KDV toplamı', amount: m.calculatedTotal, strong: true),
      ]),
      ReturnSection('İNDİRİMLER', [
        ReturnRow('Önceki dönemden devreden indirilecek KDV', amount: m.carryIn),
        ReturnRow('Bu döneme ait indirilecek KDV', amount: m.deductible),
        ReturnRow('İndirimler toplamı', amount: r2(m.carryIn + m.deductible), strong: true),
      ]),
      ReturnSection('SONUÇ', [
        ReturnRow('Bu dönemde ödenmesi gereken KDV', amount: m.payable, strong: true),
        ReturnRow('Sonraki döneme devreden KDV', amount: m.carryOut),
      ]),
    ],
    payable: m.payable,
  );
}

/// Muhtasar ve prim hizmet beyannamesi (MUHSGK) taslağı: ücretler, stopajlar, SGK.
ReturnDraft muhtasarReturn({
  required List<Payslip> slips,
  required List<Doc> docs,
  required Company company,
  required int year,
  required int month,
}) {
  double sum(double Function(Payslip) f) => r2(slips.fold(0.0, (a, s) => a + f(s)));
  var withheldBase = 0.0;
  var withheld = 0.0;
  for (final d in docs) {
    if (d.isSale || !d.status.booked || d.day.year != year || d.day.month != month) continue;
    final tax = suggestEntries(d, company).where((e) => e.account == '360').fold(0.0, (a, e) => a + e.credit);
    if (tax > 0) {
      withheldBase += d.baseTotal;
      withheld += tax;
    }
  }
  final incomeTax = sum((s) => s.incomeTax);
  final stamp = sum((s) => s.stamp);
  final sgk = sum((s) => s.sgkTotal);
  final taxes = r2(incomeTax + r2(withheld));
  return ReturnDraft(
    'Muhtasar ve Prim Hizmet Beyannamesi taslağı',
    _period(year, month),
    workday(DateTime(year, month + 1, 26)),
    [
      ReturnSection('ÜCRET ÖDEMELERİ', [
        ReturnRow('Çalışan sayısı', count: slips.length),
        ReturnRow('Gayrisafi ücret', amount: sum((s) => s.gross)),
        ReturnRow('Hesaplanan gelir vergisi', amount: sum((s) => s.grossTax)),
        ReturnRow('Asgari ücret istisnası', amount: sum((s) => s.taxExemption)),
        ReturnRow('Kesilen gelir vergisi', amount: incomeTax, strong: true),
        ReturnRow('Kesilen damga vergisi', amount: stamp),
      ]),
      ReturnSection('DİĞER STOPAJLAR', [
        ReturnRow('Serbest meslek ve kira · gayrisafi', amount: r2(withheldBase)),
        ReturnRow('Kesilen vergi', amount: r2(withheld), strong: true),
      ]),
      ReturnSection('SGK PRİM HİZMET', [
        ReturnRow('Sigortalı sayısı', count: slips.length),
        ReturnRow('Prim günü toplamı', count: slips.fold<int>(0, (a, s) => a + s.days)),
        ReturnRow('Prime esas kazanç toplamı', amount: sum((s) => s.sgkBase)),
        ReturnRow('Sigortalı payı (SGK + işsizlik)', amount: sum((s) => s.employeeSgk + s.employeeUnemployment)),
        ReturnRow('İşveren payı (SGK + işsizlik)', amount: sum((s) => s.employerSgk + s.employerUnemployment)),
        ReturnRow('Teşvik indirimi', amount: sum((s) => s.incentive)),
        ReturnRow('Ödenecek prim', amount: sgk, strong: true),
      ]),
      ReturnSection('ÖDENECEK', [
        ReturnRow('Gelir vergisi stopajı', amount: taxes),
        ReturnRow('Damga vergisi', amount: stamp),
        ReturnRow('Vergi toplamı', amount: r2(taxes + stamp), strong: true),
        ReturnRow('SGK primi (ayrı ödenir)', amount: sgk),
      ]),
    ],
    payable: r2(taxes + stamp),
  );
}
