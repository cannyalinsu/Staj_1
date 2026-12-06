import '../money.dart';
import 'extra.dart';

enum DepMethod {
  straight('Normal'),
  declining('Azalan bakiyeler');

  const DepMethod(this.label);
  final String label;
}

/// Sık kullanılan faydalı ömürler (VUK amortisman listesi; müşavir değiştirebilir).
const assetPresets = <(String, int)>[
  ('Bilgisayar, çevre birimi', 4),
  ('Büro mobilyası', 5),
  ('Binek otomobil', 5),
  ('Makine, tesis', 10),
];

/// Demirbaş kartı.
class Asset {
  const Asset({
    this.id,
    required this.companyId,
    required this.name,
    required this.cost,
    required this.date,
    required this.life,
    this.method = DepMethod.straight,
    this.docId,
    this.extra = const {},
  });

  /// Bu sürümün tanımadığı alanlar (bkz. [unknownFields]).
  final Map<String, Object?> extra;

  final String? id;
  final String companyId;
  final String name;

  /// KDV hariç maliyet.
  final double cost;
  final DateTime date;

  /// Faydalı ömür (yıl).
  final int life;
  final DepMethod method;

  /// Alındığı belge.
  final String? docId;

  /// Normal: 1/ömür; azalan: 2/ömür, en çok %50.
  double get rate {
    final r = 1 / life;
    return method == DepMethod.straight ? r : (r * 2 > 0.5 ? 0.5 : r * 2);
  }

  /// Yıl yıl ayrılan amortisman. Azalanda son yıl kalan değerin tamamı ayrılır.
  List<(int year, double amount)> schedule() {
    final out = <(int, double)>[];
    var left = cost;
    for (var i = 0; i < life && left > 0.004; i++) {
      final last = i == life - 1;
      final amount = r2(last ? left : (method == DepMethod.straight ? cost * rate : left * rate));
      out.add((date.year + i, amount > left ? r2(left) : amount));
      left = r2(left - amount);
    }
    return out;
  }

  /// [year] sonuna kadar birikmiş amortisman.
  double accumulated(int year) => r2(schedule().where((s) => s.$1 <= year).fold(0.0, (a, s) => a + s.$2));

  Asset copyWith({String? id}) => Asset(
    extra: extra,
    id: id ?? this.id,
    companyId: companyId,
    name: name,
    cost: cost,
    date: date,
    life: life,
    method: method,
    docId: docId,
  );

  Map<String, Object?> toMap() => {
    ...extra,
    'companyId': companyId,
    'name': name,
    'cost': cost,
    'date': date.millisecondsSinceEpoch,
    'life': life,
    'method': method.name,
    'docId': docId,
  };

  factory Asset.fromMap(String id, Map<String, Object?> m) => Asset(
    extra: unknownFields(m, _keys),
    id: id,
    companyId: m['companyId'] as String,
    name: m['name'] as String? ?? '',
    cost: (m['cost'] as num).toDouble(),
    date: DateTime.fromMillisecondsSinceEpoch((m['date'] as num).toInt()),
    life: (m['life'] as num).toInt(),
    method: DepMethod.values.where((v) => v.name == m['method']).firstOrNull ?? DepMethod.straight,
    docId: m['docId'] as String?,
  );
}

const _keys = {'companyId', 'name', 'cost', 'date', 'life', 'method', 'docId'};
