import 'package:material_ui/material_ui.dart';

import '../../domain/models/price_history.dart';
import '../../domain/models/subscription.dart';

/// Aboneliklere erişimin tek kaynağı. Değişince dinleyenlere haber verir.
abstract class SubscriptionRepository extends ChangeNotifier {
  Future<List<Subscription>> getAll();

  Future<Subscription?> getById(int id);

  /// Yeni kaydı ekler ya da var olanı günceller; kaydedilen hali döndürür.
  Future<Subscription> save(Subscription subscription);

  Future<void> delete(int id);

  /// Aboneliğin tutar geçmişi, eskiden yeniye.
  Future<List<AmountEntry>> amountHistory(int id);

  /// Tüm aboneliklerin tutar geçmişi (zam radarı için).
  Future<Map<int, List<AmountEntry>>> allAmountHistory();

  /// Değişken faturanın [date] dönemindeki gerçek tutarını kaydeder; en yeni
  /// kayıt aboneliğin tahmini tutarı olur.
  Future<void> recordAmount(int id, int amountMinor, DateTime date);

  /// Tüm hatırlatmaları yeniden zamanlar (açılışta ve dil değişince).
  Future<void> resyncReminders();
}
