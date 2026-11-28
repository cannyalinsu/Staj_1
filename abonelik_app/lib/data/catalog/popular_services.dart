import '../../domain/models/subscription.dart';

/// Hızlı ekleme için bilinen bir servis. Fiyat bilerek yok: ülkeye ve plana
/// göre değişir ve eskir; tutarı kullanıcı yazar.
class PopularService {
  const PopularService({
    required this.name,
    required this.category,
    required this.colorIndex,
    this.cancelUrl = '',
    this.cycleUnit = CycleUnit.month,
  });

  final String name;
  final SubscriptionCategory category;
  final int colorIndex;

  /// Hesap/iptal sayfası. Bölgeye göre değişen ya da emin olunmayanlarda boş;
  /// o zaman iptal asistanı genel adımları ve mağaza bağlantısını gösterir.
  final String cancelUrl;
  final CycleUnit cycleUnit;
}

/// Google Play üzerinden alınan aboneliklerin yönetim sayfası.
const googlePlaySubscriptionsUrl =
    'https://play.google.com/store/account/subscriptions';

/// Bağlantıların son kontrol tarihi (iptal asistanında gösterilir).
const catalogCheckedOn = '2026-11';

const _apple = 'https://apps.apple.com/account/subscriptions';
const _microsoft = 'https://account.microsoft.com/services';

/// Avrupa ve Türkiye'de yaygın abonelikler.
const popularServices = [
  PopularService(
    name: 'Netflix',
    category: SubscriptionCategory.streaming,
    colorIndex: 0,
    cancelUrl: 'https://www.netflix.com/cancelplan',
  ),
  PopularService(
    name: 'Spotify',
    category: SubscriptionCategory.music,
    colorIndex: 5,
    cancelUrl: 'https://www.spotify.com/account/subscription/',
  ),
  PopularService(
    name: 'YouTube Premium',
    category: SubscriptionCategory.streaming,
    colorIndex: 0,
    cancelUrl: 'https://www.youtube.com/paid_memberships',
  ),
  PopularService(
    name: 'Disney+',
    category: SubscriptionCategory.streaming,
    colorIndex: 2,
    cancelUrl: 'https://www.disneyplus.com/account',
  ),
  PopularService(
    name: 'Amazon Prime',
    category: SubscriptionCategory.streaming,
    colorIndex: 2,
  ),
  PopularService(
    name: 'HBO Max',
    category: SubscriptionCategory.streaming,
    colorIndex: 4,
  ),
  PopularService(
    name: 'Apple Music',
    category: SubscriptionCategory.music,
    colorIndex: 3,
    cancelUrl: _apple,
  ),
  PopularService(
    name: 'iCloud+',
    category: SubscriptionCategory.cloud,
    colorIndex: 2,
    cancelUrl: _apple,
  ),
  PopularService(
    name: 'Google One',
    category: SubscriptionCategory.cloud,
    colorIndex: 1,
    cancelUrl: googlePlaySubscriptionsUrl,
  ),
  PopularService(
    name: 'ChatGPT Plus',
    category: SubscriptionCategory.software,
    colorIndex: 5,
  ),
  PopularService(
    name: 'Microsoft 365',
    category: SubscriptionCategory.software,
    colorIndex: 6,
    cancelUrl: _microsoft,
  ),
  PopularService(
    name: 'Adobe Creative Cloud',
    category: SubscriptionCategory.software,
    colorIndex: 0,
    cancelUrl: 'https://account.adobe.com/plans',
  ),
  PopularService(
    name: 'Xbox Game Pass',
    category: SubscriptionCategory.gaming,
    colorIndex: 5,
    cancelUrl: _microsoft,
  ),
  PopularService(
    name: 'PlayStation Plus',
    category: SubscriptionCategory.gaming,
    colorIndex: 2,
  ),
  PopularService(
    name: 'Duolingo',
    category: SubscriptionCategory.education,
    colorIndex: 5,
    cancelUrl: googlePlaySubscriptionsUrl,
    cycleUnit: CycleUnit.year,
  ),
  PopularService(
    name: 'Audible',
    category: SubscriptionCategory.other,
    colorIndex: 6,
  ),
  PopularService(
    name: 'Exxen',
    category: SubscriptionCategory.streaming,
    colorIndex: 1,
  ),
  PopularService(
    name: 'TOD',
    category: SubscriptionCategory.streaming,
    colorIndex: 4,
  ),
  PopularService(
    name: 'Gain',
    category: SubscriptionCategory.streaming,
    colorIndex: 3,
  ),
];
