import '../data/repositories/subscription_repository.dart';
import '../domain/models/subscription.dart';

/// `--dart-define=SEED=true` ile çalıştırılınca, depo boşsa örnek
/// abonelikler ekler (deneme ve mağaza ekran görüntüleri için).
const seedEnabled = bool.fromEnvironment('SEED');

Future<void> seedIfEmpty(SubscriptionRepository repository) async {
  if ((await repository.getAll()).isNotEmpty) return;
  final now = DateTime.now();
  DateTime day(int d, [int monthsAgo = 2]) =>
      DateTime(now.year, now.month - monthsAgo, d);
  final samples = [
    (
      'Netflix',
      22999,
      'TRY',
      CycleUnit.month,
      day(now.day),
      SubscriptionCategory.streaming,
      1,
    ),
    (
      'Spotify',
      9999,
      'TRY',
      CycleUnit.month,
      day(now.day + 2),
      SubscriptionCategory.music,
      1,
    ),
    (
      'Kira',
      2500000,
      'TRY',
      CycleUnit.month,
      day(5),
      SubscriptionCategory.housing,
      3,
    ),
    (
      'iCloud+',
      4999,
      'TRY',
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
      'Spor salonu',
      150000,
      'TRY',
      CycleUnit.month,
      day(10),
      SubscriptionCategory.fitness,
      null,
    ),
    (
      'Elektrik',
      85000,
      'TRY',
      CycleUnit.month,
      day(22),
      SubscriptionCategory.utilities,
      0,
    ),
    (
      'Duolingo',
      59999,
      'TRY',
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
  // Son iptal günü kartları görünsün: taahhütlü spor salonu ve deneme.
  for (final s in await repository.getAll()) {
    if (s.name == 'Spor salonu') {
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
      name: 'YouTube Premium',
      amountMinor: 7999,
      currency: 'TRY',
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
    ('Disney+', 14999, SubscriptionCategory.streaming, 12),
    ('Amazon Prime', 6990, SubscriptionCategory.other, 30),
  ];
  for (final (name, amount, category, daysAgo) in cancelled) {
    await repository.save(
      Subscription(
        name: name,
        amountMinor: amount,
        currency: 'TRY',
        startDate: day(3, 8),
        category: category,
        colorIndex: color++,
        cancelledAt: DateTime(now.year, now.month, now.day - daysAgo),
      ),
    );
  }
}
