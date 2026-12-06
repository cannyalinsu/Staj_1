import 'extra.dart';

/// SGK işveren payı teşviki (5510 s. Kanun Hazine desteği). 2026'da imalat (NACE) işyerlerinde 5 puan,
/// diğerlerinde 2 puan; borcu olan ya da şartı taşımayan işyerinde yok.
enum Incentive {
  none('Teşvik yok', 0),
  standard('2 puan', 2),
  manufacturing('5 puan (imalat)', 5);

  const Incentive(this.label, this.points);
  final String label;
  final int points;

  /// Eski kayıtlar true/false tutuyordu; true eski hesapta 5 puandı.
  static Incentive fromStored(Object? v) => switch (v) {
    false => none,
    true || null => manufacturing,
    final String name => values.where((i) => i.name == name).firstOrNull ?? none,
    _ => none,
  };
}

/// Personel kartı. Ücret aylık brüt; ay içinde giren/çıkanın günü orantılanır.
class Employee {
  const Employee({
    this.id,
    required this.companyId,
    required this.name,
    this.tckn = '',
    this.title = '',
    required this.gross,
    required this.start,
    this.end,
    this.incentive = Incentive.standard,
    this.extra = const {},
  });

  /// Bu sürümün tanımadığı alanlar (bkz. [unknownFields]).
  final Map<String, Object?> extra;

  final String? id;
  final String companyId;
  final String name;
  final String tckn;
  final String title;

  /// Aylık brüt ücret.
  final double gross;
  final DateTime start;
  final DateTime? end;

  /// İşveren prim indirimi (5510 s. K. 81/ı).
  final Incentive incentive;

  /// [year]/[month] içinde çalıştığı gün (SGK ayı 30 gün sayılır).
  int daysIn(int year, int month) {
    final first = DateTime(year, month);
    final last = DateTime(year, month + 1, 0);
    final from = start.isAfter(first) ? start : first;
    final to = end != null && end!.isBefore(last) ? end! : last;
    if (from.isAfter(to)) return 0;
    if (from == first && to == last) return 30;
    final d = to.difference(from).inDays + 1;
    return d > 30 ? 30 : d;
  }

  Employee copyWith({String? id}) => Employee(
    extra: extra,
    id: id ?? this.id,
    companyId: companyId,
    name: name,
    tckn: tckn,
    title: title,
    gross: gross,
    start: start,
    end: end,
    incentive: incentive,
  );

  Map<String, Object?> toMap() => {
    ...extra,
    'companyId': companyId,
    'name': name,
    'tckn': tckn,
    'title': title,
    'gross': gross,
    'start': start.millisecondsSinceEpoch,
    'end': end?.millisecondsSinceEpoch,
    'incentive': incentive.name,
  };

  factory Employee.fromMap(String id, Map<String, Object?> m) => Employee(
    extra: unknownFields(m, _keys),
    id: id,
    companyId: m['companyId'] as String,
    name: m['name'] as String? ?? '',
    tckn: m['tckn'] as String? ?? '',
    title: m['title'] as String? ?? '',
    gross: (m['gross'] as num?)?.toDouble() ?? 0,
    start: DateTime.fromMillisecondsSinceEpoch((m['start'] as num).toInt()),
    end: m['end'] == null ? null : DateTime.fromMillisecondsSinceEpoch((m['end'] as num).toInt()),
    incentive: Incentive.fromStored(m['incentive']),
  );
}

const _keys = {'companyId', 'name', 'tckn', 'title', 'gross', 'start', 'end', 'incentive'};
