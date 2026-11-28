import 'package:material_ui/material_ui.dart';

import '../../domain/models/subscription.dart';

/// Aboneliklere erişimin tek kaynağı. Değişince dinleyenlere haber verir.
abstract class SubscriptionRepository extends ChangeNotifier {
  Future<List<Subscription>> getAll();

  Future<Subscription?> getById(int id);

  /// Yeni kaydı ekler ya da var olanı günceller; kaydedilen hali döndürür.
  Future<Subscription> save(Subscription subscription);

  Future<void> delete(int id);

  /// Tüm hatırlatmaları yeniden zamanlar (açılışta ve dil değişince).
  Future<void> resyncReminders();
}
