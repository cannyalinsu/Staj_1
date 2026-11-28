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
    this.isTrial = false,
    this.commitmentEnd,
    this.noticeDays = 0,
    this.renewMonths,
    this.cancelUrl = '',
    this.isVariable = false,
    this.installments,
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

  /// Ücretsiz deneme sürümünde: ilk ödeme ([startDate]) deneme bitince
  /// yapılır; o güne kadar iptal edilmezse ücret başlar.
  final bool isTrial;

  /// Taahhütlü sözleşmenin bitiş günü (ör. spor salonu, telefon hattı).
  final DateTime? commitmentEnd;

  /// İptal bildirim süresi (gün): bitişten en az bu kadar önce iptal edilmeli.
  final int noticeDays;

  /// Süresinde iptal edilmezse sözleşme kaç ay uzar; `null` ise uzamaz.
  final int? renewMonths;

  /// Servisin iptal/hesap sayfası (boş olabilir).
  final String cancelUrl;

  /// Tutarı her dönem değişen fatura (elektrik, su): [amountMinor] tahmindir,
  /// gerçek tutarlar tutar geçmişine girilir.
  final bool isVariable;

  /// Taksitli alışverişte taksit sayısı; bu kadar ödemeden sonra biter.
  /// Düzenli aboneliklerde `null`.
  final int? installments;

  bool get isInstallment => installments != null;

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

  /// [from] gününde ya da sonrasındaki ilk ödemenin sırası (0 = ilk).
  int _nextIndex(DateTime from) {
    final day = _day(from);
    var n = _estimateIndex(day);
    while (n > 0 && !occurrence(n - 1).isBefore(day)) {
      n--;
    }
    while (occurrence(n).isBefore(day)) {
      n++;
    }
    return n;
  }

  /// [from] gününde ya da sonrasındaki ilk ödeme tarihi. Taksitler
  /// bittiyse son taksitin tarihi; önce [hasEnded] bakılmalı.
  DateTime nextPayment(DateTime from) {
    final n = _nextIndex(from);
    final last = installments;
    return occurrence(last != null && n >= last ? last - 1 : n);
  }

  /// Taksitli alışverişin bütün taksitleri [from] gününden önce ödendi.
  bool hasEnded(DateTime from) {
    final last = installments;
    return last != null && _nextIndex(from) >= last;
  }

  /// [from] gününden önce ödenmiş taksit sayısı (taksitli değilse 0).
  int paidInstallments(DateTime from) {
    final last = installments;
    if (last == null) return 0;
    final n = _nextIndex(from);
    return n > last ? last : n;
  }

  /// [start] (dahil) ile [end] (hariç) arasındaki ödeme tarihleri.
  List<DateTime> paymentsBetween(DateTime start, DateTime end) {
    final result = <DateTime>[];
    final limit = _day(end);
    final last = installments;
    final first = _nextIndex(start);
    for (var n = first; n < first + 400; n++) {
      if (last != null && n >= last) break;
      final date = occurrence(n);
      if (!date.isBefore(limit)) break;
      result.add(date);
    }
    return result;
  }

  /// [from] gününden itibaren bir yılda ödenecek tutar (kuruş). Taksitlerde
  /// kalan taksitler kadar; diğerlerinde [yearlyCostMinor].
  double costWithinYear(DateTime from) {
    if (installments == null) return yearlyCostMinor;
    final end = DateTime(from.year + 1, from.month, from.day);
    return (paymentsBetween(from, end).length * amountMinor).toDouble();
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

  /// [from] gününden sonraki en yakın "son iptal günü": deneme bitişi ya da
  /// sözleşmenin bildirim süresi. Sözleşme uzuyorsa sonraki dönem sayılır.
  /// İptal edilmişse ya da yaklaşan bir tarih yoksa `null`.
  CancelDeadline? cancelDeadline(DateTime from) {
    if (!isActive) return null;
    final today = _day(from);
    CancelDeadline? best;
    void consider(CancelDeadline d) {
      if (best == null || d.date.isBefore(best!.date)) best = d;
    }

    final first = _day(startDate);
    if (isTrial && !first.isBefore(today)) {
      consider(CancelDeadline(DeadlineKind.trial, first, first));
    }
    final end0 = commitmentEnd;
    if (end0 != null) {
      final base = _day(end0);
      final renew = renewMonths;
      for (var k = 0; k < 600; k++) {
        if (k > 0 && (renew == null || renew <= 0)) break;
        final end = _addMonths(base, k * (renew ?? 0));
        final last = DateTime(end.year, end.month, end.day - noticeDays);
        if (!last.isBefore(today)) {
          consider(CancelDeadline(DeadlineKind.contract, last, end));
          break;
        }
      }
    }
    return best;
  }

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
    bool? isTrial,
    DateTime? Function()? commitmentEnd,
    int? noticeDays,
    int? Function()? renewMonths,
    String? cancelUrl,
    bool? isVariable,
    int? Function()? installments,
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
      isTrial: isTrial ?? this.isTrial,
      commitmentEnd: commitmentEnd != null
          ? commitmentEnd()
          : this.commitmentEnd,
      noticeDays: noticeDays ?? this.noticeDays,
      renewMonths: renewMonths != null ? renewMonths() : this.renewMonths,
      cancelUrl: cancelUrl ?? this.cancelUrl,
      isVariable: isVariable ?? this.isVariable,
      installments: installments != null ? installments() : this.installments,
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
    'is_trial': isTrial ? 1 : 0,
    'commitment_end': commitmentEnd == null ? null : _dateKey(commitmentEnd!),
    'notice_days': noticeDays,
    'renew_months': renewMonths,
    'cancel_url': cancelUrl,
    'is_variable': isVariable ? 1 : 0,
    'installments': installments,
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
      isTrial: map['is_trial'] == 1,
      commitmentEnd: switch (map['commitment_end']) {
        final String s => DateTime.parse(s),
        _ => null,
      },
      noticeDays: map['notice_days'] as int? ?? 0,
      renewMonths: map['renew_months'] as int?,
      cancelUrl: map['cancel_url'] as String? ?? '',
      isVariable: map['is_variable'] == 1,
      installments: map['installments'] as int?,
    );
  }

  static String _dateKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}

enum DeadlineKind { trial, contract }

/// Bir aboneliğin "son iptal günü".
class CancelDeadline {
  const CancelDeadline(this.kind, this.date, this.endsOn);

  final DeadlineKind kind;

  /// Bu güne kadar (dahil) iptal edilmeli.
  final DateTime date;

  /// Deneme ya da sözleşme bu gün biter (ücret başlar / sözleşme uzar).
  final DateTime endsOn;

  /// [today]'den kaç gün sonra (bugün = 0).
  int daysLeft(DateTime today) => DateTime.utc(
    date.year,
    date.month,
    date.day,
  ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
}
