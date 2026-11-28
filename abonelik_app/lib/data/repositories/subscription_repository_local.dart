import '../../domain/models/subscription.dart';
import '../services/database_service.dart';
import '../services/reminder_service.dart';
import 'subscription_repository.dart';

/// [SubscriptionRepository]'nin SQLite ile çalışan hali.
class SubscriptionRepositoryLocal extends SubscriptionRepository {
  SubscriptionRepositoryLocal({
    required this._database,
    required this._reminders,
  });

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
    } else {
      await _database.db.update(
        'subscriptions',
        map,
        where: 'id = ?',
        whereArgs: [subscription.id],
      );
      saved = subscription;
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
    // Değer kontrolü kayıtları da gitsin.
    await _database.db.delete(
      'usage_checks',
      where: 'subscription_id = ?',
      whereArgs: [id],
    );
    await _reminders.cancel(id);
    notifyListeners();
  }

  @override
  Future<void> resyncReminders() async {
    for (final subscription in await getAll()) {
      await _reminders.sync(subscription);
    }
  }
}
