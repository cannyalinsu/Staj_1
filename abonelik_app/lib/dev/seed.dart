import '../data/repositories/subscription_repository.dart';
import '../domain/models/subscription.dart';
import '../ui/core/view_models/preferences.dart';

/// `--dart-define=SEED=tr|en|de` ile çalıştırılınca, depo boşsa o dilde ve
/// para biriminde örnek abonelikler ekler (deneme ve mağaza ekran
/// görüntüleri için). `SEED=true` dili zorlamaz: otomatik seçilen dilde ekler.
const _seed = String.fromEnvironment('SEED');
const seedEnabled = _seed != '';

Future<void> seedIfEmpty(
  SubscriptionRepository repository,
  Preferences preferences,
) async {
  if ((await repository.getAll()).isNotEmpty) return;
  const forced = {'tr', 'en', 'de'};
  final lang = forced.contains(_seed) ? _seed : preferences.locale.languageCode;
  final tr = lang == 'tr';
  final cur = tr ? 'TRY' : 'EUR';
  if (forced.contains(_seed)) await preferences.setLanguage(lang);
  await preferences.setMainCurrency(cur);

  String t(String inTr, String inEn, String inDe) => switch (lang) {
    'en' => inEn,
    'de' => inDe,
    _ => inTr,
  };
  int m(int inTry, int inEur) => tr ? inTry : inEur;

  final now = DateTime.now();
  DateTime day(int d, [int monthsAgo = 2]) =>
      DateTime(now.year, now.month - monthsAgo, d);
  DateTime ago(int months, int d) => DateTime(now.year, now.month - months, d);

  final rent = t('Kira', 'Rent', 'Miete');
  final gym = t('Spor salonu', 'Gym', 'Fitnessstudio');
  final power = t('Elektrik', 'Electricity', 'Strom');
  final samples = [
    (
      'Netflix',
      m(22999, 1399),
      cur,
      CycleUnit.month,
      day(now.day),
      SubscriptionCategory.streaming,
      1,
    ),
    (
      'Spotify',
      m(9999, 1199),
      cur,
      CycleUnit.month,
      day(now.day + 2),
      SubscriptionCategory.music,
      1,
    ),
    (
      rent,
      m(2500000, 95000),
      cur,
      CycleUnit.month,
      day(5),
      SubscriptionCategory.housing,
      3,
    ),
    (
      'iCloud+',
      m(4999, 299),
      cur,
      CycleUnit.month,
      day(14),
      SubscriptionCategory.cloud,
      null,
    ),
    (
      'ChatGPT Plus',
      2000,
      'USD',
      CycleUnit.month,
      day(20),
      SubscriptionCategory.software,
      1,
    ),
    (
      gym,
      m(150000, 3990),
      cur,
      CycleUnit.month,
      day(10),
      SubscriptionCategory.fitness,
      null,
    ),
    (
      power,
      m(85000, 7500),
      cur,
      CycleUnit.month,
      day(22),
      SubscriptionCategory.utilities,
      0,
    ),
    (
      'Duolingo',
      m(59999, 8399),
      cur,
      CycleUnit.year,
      day(15, 5),
      SubscriptionCategory.education,
      7,
    ),
  ];
  var color = 0;
  for (final (name, amount, currency, unit, start, category, remind)
      in samples) {
    await repository.save(
      Subscription(
        name: name,
        amountMinor: amount,
        currency: currency,
        cycleUnit: unit,
        startDate: start,
        category: category,
        colorIndex: color++,
        remindDaysBefore: remind,
      ),
    );
  }
  // Zam radarı, fatura geçmişi ve son iptal günü kartları görünsün.
  for (final s in await repository.getAll()) {
    final id = s.id!;
    if (s.name == 'Netflix') {
      await repository.save(
        s.copyWith(cancelUrl: 'https://www.netflix.com/cancelplan'),
      );
      await repository.recordAmount(id, m(18999, 1299), s.startDate);
      await repository.recordAmount(id, m(22999, 1399), ago(1, 1));
    } else if (s.name == 'Spotify') {
      await repository.recordAmount(id, m(5999, 1099), s.startDate);
      await repository.recordAmount(id, m(9999, 1199), ago(1, 1));
    } else if (s.name == power) {
      await repository.save(s.copyWith(isVariable: true));
      await repository.recordAmount(id, m(72000, 6800), ago(2, 22));
      await repository.recordAmount(id, m(91000, 8200), ago(1, 22));
      await repository.recordAmount(id, m(85000, 7500), ago(0, 1));
    } else if (s.name == gym) {
      await repository.save(
        s.copyWith(
          commitmentEnd: () => DateTime(now.year, now.month, now.day + 34),
          noticeDays: 30,
          renewMonths: () => 12,
        ),
      );
    }
  }
  await repository.save(
    Subscription(
      name: t('Telefon', 'Phone', 'Handy'),
      amountMinor: m(250000, 4999),
      currency: cur,
      startDate: ago(4, 8),
      category: SubscriptionCategory.phone,
      colorIndex: color++,
      installments: 12,
    ),
  );
  await repository.save(
    Subscription(
      name: 'YouTube Premium',
      amountMinor: m(7999, 1299),
      currency: cur,
      startDate: DateTime(now.year, now.month, now.day + 9),
      category: SubscriptionCategory.streaming,
      colorIndex: color++,
      remindDaysBefore: 1,
      isTrial: true,
      cancelUrl: 'https://www.youtube.com/paid_memberships',
    ),
  );
  // Tasarruf sekmesi boş görünmesin: iki iptal edilmiş abonelik.
  final cancelled = [
    ('Disney+', m(14999, 999), SubscriptionCategory.streaming, 12),
    ('Amazon Prime', m(6990, 899), SubscriptionCategory.other, 30),
  ];
  for (final (name, amount, category, daysAgo) in cancelled) {
    await repository.save(
      Subscription(
        name: name,
        amountMinor: amount,
        currency: cur,
        startDate: day(3, 8),
        category: category,
        colorIndex: color++,
        cancelledAt: DateTime(now.year, now.month, now.day - daysAgo),
      ),
    );
  }
}
