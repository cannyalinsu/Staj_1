/// Ödeme döngüsünün birimi.
enum CycleUnit { day, week, month, year }

/// Aboneliğin türü; liste ikonu ve istatistikler için.
enum SubscriptionCategory {
  streaming,
  music,
  software,
  cloud,
  gaming,
  news,
  fitness,
  phone,
  utilities,
  housing,
  insurance,
  education,
  other,
}

/// Uygulamanın desteklediği para birimleri (ISO 4217).
const supportedCurrencies = [
  'TRY',
  'EUR',
  'USD',
  'GBP',
  'CHF',
  'PLN',
  'SEK',
  'NOK',
  'DKK',
  'CZK',
  'HUF',
  'RON',
];

/// Tekrarlayan bir ödeme (abonelik).
///
/// Sonraki ödeme tarihi saklanmaz; [startDate] ve döngüden her seferinde
/// hesaplanır. Böylece tarih "eskimez".
class Subscription {
  const Subscription({
    this.id,
    required this.name,
    required this.amountMinor,
    required this.currency,
    this.cycleUnit = CycleUnit.month,
    this.cycleCount = 1,
    required this.startDate,
    this.category = SubscriptionCategory.other,
    this.colorIndex = 0,
    this.remindDaysBefore,
    this.note = '',
    this.cancelledAt,
  });

  final int? id;
  final String name;

  /// Tutar kuruş/sent cinsinden (ör. 9,99 € → 999). Kayan nokta hatası olmaz.
  final int amountMinor;
  final String currency;
  final CycleUnit cycleUnit;

  /// "Her [cycleCount] [cycleUnit]da bir" (ör. 3 ay).
  final int cycleCount;

  /// İlk ödeme günü; sonraki ödemeler buna göre sayılır.
  final DateTime startDate;
  final SubscriptionCategory category;
  final int colorIndex;

  /// Ödemeden kaç gün önce bildirim gelsin; `null` ise bildirim yok.
  final int? remindDaysBefore;
  final String note;

  /// Kullanıcı iptal ettiğini işaretlediyse o gün; aktifse `null`.
  /// İptal edilenler ödeme listesinden çıkar, tasarrufa sayılır.
  final DateTime? cancelledAt;

  bool get isActive => cancelledAt == null;

  double get amount => amountMinor / 100;

  /// [n]. ödemenin tarihi (0 = [startDate]).
  ///
  /// Ay/yıl döngülerinde gün, ayın son gününe kırpılır: 31 Ocak'ta başlayan
  /// aylık abonelik Şubat'ta 28/29'unda, Mart'ta yine 31'inde ödenir.
  DateTime occurrence(int n) {
    final s = _day(startDate);
    switch (cycleUnit) {
      case CycleUnit.day:
        return DateTime(s.year, s.month, s.day + n * cycleCount);
      case CycleUnit.week:
        return DateTime(s.year, s.month, s.day + n * 7 * cycleCount);
      case CycleUnit.month:
        return _addMonths(s, n * cycleCount);
      case CycleUnit.year:
        return _addMonths(s, n * 12 * cycleCount);
    }
  }

  /// [from] gününde ya da sonrasındaki ilk ödeme tarihi.
  DateTime nextPayment(DateTime from) {
    final day = _day(from);
    var n = _estimateIndex(day);
    while (n > 0 && !occurrence(n - 1).isBefore(day)) {
      n--;
    }
    while (occurrence(n).isBefore(day)) {
      n++;
    }
    return occurrence(n);
  }

  /// [start] (dahil) ile [end] (hariç) arasındaki ödeme tarihleri.
  List<DateTime> paymentsBetween(DateTime start, DateTime end) {
    final result = <DateTime>[];
    var date = nextPayment(start);
    final limit = _day(end);
    var n = 0;
    while (date.isBefore(limit) && n < 400) {
      result.add(date);
      date = _nextAfter(date);
      n++;
    }
    return result;
  }

  /// Aylık ortalama maliyet (kuruş). Yıllık 120 € → aylık 10 €.
  double get monthlyCostMinor {
    final perCycle = amountMinor / cycleCount;
    return switch (cycleUnit) {
      CycleUnit.day => perCycle * 365.25 / 12,
      CycleUnit.week => perCycle * 52.1775 / 12,
      CycleUnit.month => perCycle,
      CycleUnit.year => perCycle / 12,
    };
  }

  double get yearlyCostMinor => monthlyCostMinor * 12;

  DateTime _nextAfter(DateTime date) =>
      nextPayment(DateTime(date.year, date.month, date.day + 1));

  /// Döngü sayısını kabaca tahmin eder; döngüler bunu düzeltir.
  int _estimateIndex(DateTime day) {
    final s = _day(startDate);
    if (!day.isAfter(s)) return 0;
    final n = switch (cycleUnit) {
      CycleUnit.day => day.difference(s).inDays ~/ cycleCount,
      CycleUnit.week => day.difference(s).inDays ~/ (7 * cycleCount),
      CycleUnit.month =>
        ((day.year - s.year) * 12 + day.month - s.month) ~/ cycleCount,
      CycleUnit.year => (day.year - s.year) ~/ cycleCount,
    };
    return n < 0 ? 0 : n;
  }

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  static DateTime _addMonths(DateTime d, int months) {
    final total = d.month - 1 + months;
    final year = d.year + total ~/ 12;
    final month = total % 12 + 1;
    final lastDay = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, d.day > lastDay ? lastDay : d.day);
  }

  Subscription copyWith({
    int? id,
    String? name,
    int? amountMinor,
    String? currency,
    CycleUnit? cycleUnit,
    int? cycleCount,
    DateTime? startDate,
    SubscriptionCategory? category,
    int? colorIndex,
    int? Function()? remindDaysBefore,
    String? note,
    DateTime? Function()? cancelledAt,
  }) {
    return Subscription(
      id: id ?? this.id,
      name: name ?? this.name,
      amountMinor: amountMinor ?? this.amountMinor,
      currency: currency ?? this.currency,
      cycleUnit: cycleUnit ?? this.cycleUnit,
      cycleCount: cycleCount ?? this.cycleCount,
      startDate: startDate ?? this.startDate,
      category: category ?? this.category,
      colorIndex: colorIndex ?? this.colorIndex,
      remindDaysBefore: remindDaysBefore != null
          ? remindDaysBefore()
          : this.remindDaysBefore,
      note: note ?? this.note,
      cancelledAt: cancelledAt != null ? cancelledAt() : this.cancelledAt,
    );
  }

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'amount_minor': amountMinor,
    'currency': currency,
    'cycle_unit': cycleUnit.name,
    'cycle_count': cycleCount,
    'start_date': _dateKey(startDate),
    'category': category.name,
    'color': colorIndex,
    'remind_days': remindDaysBefore,
    'note': note,
    'cancelled_at': cancelledAt == null ? null : _dateKey(cancelledAt!),
  };

  factory Subscription.fromMap(Map<String, Object?> map) {
    return Subscription(
      id: map['id'] as int?,
      name: map['name'] as String,
      amountMinor: map['amount_minor'] as int,
      currency: map['currency'] as String,
      cycleUnit:
          CycleUnit.values.asNameMap()[map['cycle_unit']] ?? CycleUnit.month,
      cycleCount: map['cycle_count'] as int,
      startDate: DateTime.parse(map['start_date'] as String),
      category:
          SubscriptionCategory.values.asNameMap()[map['category']] ??
          SubscriptionCategory.other,
      colorIndex: map['color'] as int,
      remindDaysBefore: map['remind_days'] as int?,
      note: map['note'] as String? ?? '',
      cancelledAt: switch (map['cancelled_at']) {
        final String s => DateTime.parse(s),
        _ => null,
      },
    );
  }

  static String _dateKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}
