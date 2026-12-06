import 'models/employee.dart';
import 'money.dart';
import 'posting.dart';

/// Yıllık bordro parametreleri. Her 1 Ocak (ve asgari ücret değişince) güncellenmeli.
class PayrollRules {
  const PayrollRules({
    required this.year,
    required this.minGross,
    required this.brackets,
    this.ceilingFactor = 9,
    this.employeeSgk = 0.14,
    this.employeeUnemployment = 0.01,
    this.employerSgk = 0.2175,
    this.employerUnemployment = 0.02,
    this.incentive = 0.05,
    this.stampRate = 0.00759,
  });

  final int year;

  /// Aylık brüt asgari ücret (SGK tabanı ve vergi istisnasının ölçüsü).
  final double minGross;

  /// Ücret gelir vergisi tarifesi: (dilim üst sınırı, oran). Son dilim sınırsız.
  final List<(double, double)> brackets;

  /// SGK tavanı = asgari ücret × bu kat.
  final double ceilingFactor;
  final double employeeSgk;
  final double employeeUnemployment;
  final double employerSgk;
  final double employerUnemployment;

  /// Teşvikle düşen işveren puanı.
  final double incentive;
  final double stampRate;

  double get ceiling => r2(minGross * ceilingFactor);

  /// 2026: asgari ücret brüt 33.030, tavan 9 kat, tarife 190 bin / 400 bin / 1,5 milyon / 5,3 milyon.
  /// İşveren oranı kaynaklarda çelişkili (%21,75 + %2); müşavirce teyit edilmeli.
  static const y2026 = PayrollRules(
    year: 2026,
    minGross: 33030,
    brackets: [(190000, 0.15), (400000, 0.20), (1500000, 0.27), (5300000, 0.35), (double.infinity, 0.40)],
  );

  static const _all = [y2026];

  static PayrollRules forYear(int year) =>
      _all.where((r) => r.year == year).firstOrNull ?? (year < _all.first.year ? _all.first : _all.last);

  /// Yıl başından birikmiş matrah için toplam vergi.
  double tax(double cumulative) {
    var left = cumulative;
    var low = 0.0;
    var out = 0.0;
    for (final (top, rate) in brackets) {
      if (left <= 0) break;
      final part = (top - low) < left ? top - low : left;
      out += part * rate;
      left -= part;
      low = top;
    }
    return out;
  }
}

/// Bir çalışanın bir aylık bordrosu.
class Payslip {
  Payslip(this.employee, this.year, this.month);
  final Employee employee;
  final int year;
  final int month;
  int days = 0;
  double gross = 0;

  /// Prime esas kazanç.
  double sgkBase = 0;
  double employeeSgk = 0;
  double employeeUnemployment = 0;

  /// Gelir vergisi matrahı ve yıl başından birikmişi (bu ay dahil).
  double taxBase = 0;
  double cumulativeBase = 0;

  /// Asgari ücret istisnası düşülmeden ve düşüldükten sonra.
  double grossTax = 0;
  double taxExemption = 0;
  double incomeTax = 0;
  double stamp = 0;
  double employerSgk = 0;
  double employerUnemployment = 0;
  double incentive = 0;

  double get net => r2(gross - employeeSgk - employeeUnemployment - incomeTax - stamp);
  double get sgkTotal => r2(employeeSgk + employeeUnemployment + employerSgk + employerUnemployment - incentive);
  double get cost => r2(gross + employerSgk + employerUnemployment - incentive);
}

/// [year]/[month] bordrosu; çalışmadığı ayda null. Vergi yıl başından birikimli hesaplanır.
Payslip? payslip(Employee e, int year, int month) {
  final rules = PayrollRules.forYear(year);
  var cum = 0.0;
  var cumMin = 0.0;
  Payslip? out;
  for (var m = 1; m <= month; m++) {
    final days = e.daysIn(year, m);
    if (days == 0) continue;
    final s = Payslip(e, year, m)..days = days;
    s.gross = r2(e.gross * days / 30);
    final ceiling = rules.ceiling * days / 30;
    final floor = rules.minGross * days / 30;
    s.sgkBase = r2(s.gross > ceiling ? ceiling : (s.gross < floor ? floor : s.gross));
    s.employeeSgk = r2(s.sgkBase * rules.employeeSgk);
    s.employeeUnemployment = r2(s.sgkBase * rules.employeeUnemployment);
    s.taxBase = r2(s.gross - s.employeeSgk - s.employeeUnemployment);
    s.grossTax = r2(rules.tax(cum + s.taxBase) - rules.tax(cum));
    // Asgari ücret istisnası: asgari ücretin matrahına düşen vergi kadar.
    final minBase = floor * (1 - rules.employeeSgk - rules.employeeUnemployment);
    final exempt = r2(rules.tax(cumMin + minBase) - rules.tax(cumMin));
    s.taxExemption = exempt > s.grossTax ? s.grossTax : exempt;
    s.incomeTax = r2(s.grossTax - s.taxExemption);
    final stamp = r2((s.gross - floor) * rules.stampRate);
    s.stamp = stamp > 0 ? stamp : 0;
    s.employerSgk = r2(s.sgkBase * rules.employerSgk);
    s.employerUnemployment = r2(s.sgkBase * rules.employerUnemployment);
    s.incentive = e.incentive ? r2(s.sgkBase * rules.incentive) : 0;
    cum = r2(cum + s.taxBase);
    cumMin = r2(cumMin + minBase);
    s.cumulativeBase = cum;
    if (m == month) out = s;
  }
  return out;
}

/// Firmanın aylık bordrosu.
List<Payslip> payroll(Iterable<Employee> staff, int year, int month) =>
    [for (final e in staff) ?payslip(e, year, month)];

/// Bordro tahakkuk kaydı (ay sonu): 770 / 335, 360, 361.
List<Entry> payrollEntries(List<Payslip> slips) {
  if (slips.isEmpty) return const [];
  double sum(double Function(Payslip) f) => r2(slips.fold(0.0, (a, s) => a + f(s)));
  final taxes = sum((s) => s.incomeTax + s.stamp);
  final cost = sum((s) => s.cost);
  final net = sum((s) => s.net);
  return [
    Entry('770', debit: cost, note: 'Brüt ücret ve işveren primi'),
    Entry('335', credit: net, note: 'Net ücretler'),
    if (taxes > 0) Entry('360', credit: taxes, note: 'Gelir ve damga vergisi'),
    // Kuruş farkı kalmasın diye SGK kalemi farktan bulunur.
    Entry('361', credit: r2(cost - net - taxes), note: 'SGK primleri'),
  ];
}
