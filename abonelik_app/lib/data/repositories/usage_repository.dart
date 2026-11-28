import 'package:material_ui/material_ui.dart';

import '../../domain/models/usage_check.dart';
import '../services/database_service.dart';

/// Değer kontrolü kayıtları. Değişince dinleyenlere haber verir.
abstract class UsageRepository extends ChangeNotifier {
  /// [month] ayına ait kayıtlar.
  Future<List<UsageCheck>> getForMonth(DateTime month);

  /// Her aboneliğin en son kaydı (abonelik kimliğine göre).
  Future<Map<int, UsageCheck>> latestBySubscription();

  /// Aynı abonelik ve ay için kayıt varsa üzerine yazar.
  Future<void> save(UsageCheck check);
}

class UsageRepositoryLocal extends UsageRepository {
  UsageRepositoryLocal({required this._database});

  final DatabaseService _database;

  @override
  Future<List<UsageCheck>> getForMonth(DateTime month) async {
    final rows = await _database.db.query(
      'usage_checks',
      where: 'month = ?',
      whereArgs: [UsageCheck.monthKey(month)],
    );
    return rows.map(UsageCheck.fromMap).toList();
  }

  @override
  Future<Map<int, UsageCheck>> latestBySubscription() async {
    final rows = await _database.db.query('usage_checks', orderBy: 'month');
    return {
      for (final check in rows.map(UsageCheck.fromMap))
        check.subscriptionId: check,
    };
  }

  @override
  Future<void> save(UsageCheck check) async {
    await _database.db.rawInsert(
      'INSERT OR REPLACE INTO usage_checks '
      '(subscription_id, month, bucket, decision) VALUES (?, ?, ?, ?)',
      [
        check.subscriptionId,
        UsageCheck.monthKey(check.month),
        check.bucket.name,
        check.decision.name,
      ],
    );
    notifyListeners();
  }
}
