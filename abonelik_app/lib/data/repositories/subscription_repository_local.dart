import '../../domain/models/price_history.dart';
import '../../domain/models/subscription.dart';
import '../services/database_service.dart';
import '../services/reminder_service.dart';
import 'subscription_repository.dart';

/// [SubscriptionRepository]'nin SQLite ile çalışan hali.
class SubscriptionRepositoryLocal extends SubscriptionRepository {
  SubscriptionRepositoryLocal({
    required this._database,
    required this._reminders,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  final DatabaseService _database;
  final ReminderService _reminders;

  @override
  Future<List<Subscription>> getAll() async {
    final rows = await _database.db.query(
      'subscriptions',
      orderBy: 'name COLLATE NOCASE',
    );
    return rows.map(Subscription.fromMap).toList();
  }

  @override
  Future<Subscription?> getById(int id) async {
    final rows = await _database.db.query(
      'subscriptions',
      where: 'id = ?',
      whereArgs: [id],
    );
    return rows.isEmpty ? null : Subscription.fromMap(rows.first);
  }

  @override
  Future<Subscription> save(Subscription subscription) async {
    final map = subscription.toMap()..remove('id');
    final Subscription saved;
    if (subscription.id == null) {
      final id = await _database.db.insert('subscriptions', map);
      saved = subscription.copyWith(id: id);
      // İlk tutar, ilk ödeme gününden geçerli.
      await _addHistory(id, subscription.amountMinor, subscription.startDate);
    } else {
      final old = await getById(subscription.id!);
      await _database.db.update(
        'subscriptions',
        map,
        where: 'id = ?',
        whereArgs: [subscription.id],
      );
      saved = subscription;
      if (old != null && old.amountMinor != subscription.amountMinor) {
        await _addHistory(subscription.id!, subscription.amountMinor, _clock());
      }
    }
    await _reminders.sync(saved);
    notifyListeners();
    return saved;
  }

  @override
  Future<void> delete(int id) async {
    await _database.db.delete(
      'subscriptions',
      where: 'id = ?',
      whereArgs: [id],
    );
    await _database.db.delete(
      'amount_history',
      where: 'subscription_id = ?',
      whereArgs: [id],
    );
    // Değer kontrolü kayıtları da gitsin.
    await _database.db.delete(
      'usage_checks',
      where: 'subscription_id = ?',
      whereArgs: [id],
    );
    await _reminders.cancel(id);
    notifyListeners();
  }

  Future<void> _addHistory(int id, int amountMinor, DateTime date) =>
      _database.db.insert(
        'amount_history',
        AmountEntry(date: date, amountMinor: amountMinor).toMap(id),
      );

  @override
  Future<List<AmountEntry>> amountHistory(int id) async {
    final rows = await _database.db.query(
      'amount_history',
      where: 'subscription_id = ?',
      whereArgs: [id],
      orderBy: 'date, id',
    );
    return rows.map(AmountEntry.fromMap).toList();
  }

  @override
  Future<Map<int, List<AmountEntry>>> allAmountHistory() async {
    final rows = await _database.db.query(
      'amount_history',
      orderBy: 'date, id',
    );
    final result = <int, List<AmountEntry>>{};
    for (final row in rows) {
      (result[row['subscription_id'] as int] ??= []).add(
        AmountEntry.fromMap(row),
      );
    }
    return result;
  }

  @override
  Future<void> recordAmount(int id, int amountMinor, DateTime date) async {
    await _addHistory(id, amountMinor, date);
    final latest = AmountEntry.normalize(await amountHistory(id)).last;
    await _database.db.update(
      'subscriptions',
      {'amount_minor': latest.amountMinor},
      where: 'id = ?',
      whereArgs: [id],
    );
    final s = await getById(id);
    if (s != null) await _reminders.sync(s);
    notifyListeners();
  }

  @override
  Future<void> resyncReminders() async {
    for (final subscription in await getAll()) {
      await _reminders.sync(subscription);
    }
  }
}
