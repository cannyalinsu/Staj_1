import 'subscription.dart';

/// Değer kontrolünde verilen karar. "İptal" bir niyettir: uygulama iptal
/// etmez, kullanıcıyı iptal asistanına yönlendirir.
enum UsageDecision { keep, later, cancel }

/// Kullanım sıklığı seçenekleri ve hesapta kullanılan temsili sayılar.
enum UsageBucket {
  none(0),
  few(2),
  some(7),
  many(15);

  const UsageBucket(this.uses);

  /// Kullanım başına maliyet hesabında kullanılan sayı.
  final int uses;
}

/// Bir aboneliğin bir aydaki kullanım yoklaması.
class UsageCheck {
  const UsageCheck({
    this.id,
    required this.subscriptionId,
    required this.month,
    required this.bucket,
    required this.decision,
  });

  final int? id;
  final int subscriptionId;

  /// Ayın ilk günü.
  final DateTime month;
  final UsageBucket bucket;
  final UsageDecision decision;

  /// Bu ay hiç kullanılmadı.
  bool get unused => bucket == UsageBucket.none;

  /// "2026-11" biçiminde ay anahtarı.
  static String monthKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';

  Map<String, Object?> toMap() => {
    'id': id,
    'subscription_id': subscriptionId,
    'month': monthKey(month),
    'bucket': bucket.name,
    'decision': decision.name,
  };

  factory UsageCheck.fromMap(Map<String, Object?> map) {
    final parts = (map['month'] as String).split('-');
    return UsageCheck(
      id: map['id'] as int?,
      subscriptionId: map['subscription_id'] as int,
      month: DateTime(int.parse(parts[0]), int.parse(parts[1])),
      bucket: UsageBucket.values.asNameMap()[map['bucket']] ?? UsageBucket.some,
      decision:
          UsageDecision.values.asNameMap()[map['decision']] ??
          UsageDecision.keep,
    );
  }
}

/// Kira, fatura, sigorta ve taksit gibi kullanıma bağlı olmayan ödemeler değer
/// kontrolüne girmez.
bool needsUsageCheck(Subscription s) =>
    s.isActive &&
    s.id != null &&
    !s.isVariable &&
    !s.isInstallment &&
    !const {
      SubscriptionCategory.housing,
      SubscriptionCategory.utilities,
      SubscriptionCategory.insurance,
    }.contains(s.category);
