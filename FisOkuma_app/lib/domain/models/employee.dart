import 'extra.dart';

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
    this.incentive = true,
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

  /// 5 puanlık işveren prim indirimi (5510 s. K. 81/ı) uygulanır mı.
  final bool incentive;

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
    'incentive': incentive,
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
    incentive: m['incentive'] != false,
  );
}

const _keys = {'companyId', 'name', 'tckn', 'title', 'gross', 'start', 'end', 'incentive'};
