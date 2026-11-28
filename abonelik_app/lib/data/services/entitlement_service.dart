import 'dart:async';

import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Pro planları. Kimlikler Play Console'daki ürün kimlikleriyle aynı olmalı.
enum ProPlan {
  yearly('subtrack_pro_yearly'),
  lifetime('subtrack_pro_lifetime');

  const ProPlan(this.productId);

  final String productId;

  static ProPlan? fromId(String id) =>
      values.where((p) => p.productId == id).firstOrNull;
}

/// Mağazadan gelen fiyatıyla bir plan.
class ProProduct {
  const ProProduct({required this.plan, required this.price});

  final ProPlan plan;

  /// Mağazanın biçimlediği fiyat (ör. "₺199,99").
  final String price;
}

/// Kullanıcının Pro olup olmadığı ve satın alma.
abstract class EntitlementService {
  bool get isPro;

  /// Pro durumu değişince yeni değer.
  Stream<bool> get changes;

  Future<void> init();

  /// Satılabilir planlar; mağazaya ulaşılamazsa boş.
  Future<List<ProProduct>> products();

  /// Satın alma akışını başlatır; sonuç [changes] ile gelir. Akış
  /// başlatılamadıysa `false`.
  Future<bool> buy(ProPlan plan);

  /// Önceki satın alımları geri yükler (telefon değişince).
  Future<void> restore();
}

/// Google Play Faturalandırma ile çalışan hali.
///
/// Sunucu yok: satın alma telefonda doğrulanır ve sonuç önbelleğe yazılır.
/// Açılışta Play'den sahip olunan ürünler sorulur; yıllık abonelik
/// biterse Play onu artık döndürmez ve Pro kapanır.
class PlayEntitlementService implements EntitlementService {
  PlayEntitlementService({
    required this._prefs,
    InAppPurchase? store,
    this.forcePro = false,
  }) : _store = store ?? InAppPurchase.instance;

  static const _cacheKey = 'pro';

  final SharedPreferencesAsync _prefs;
  final InAppPurchase _store;

  /// Geliştirme için: `--dart-define=PRO=true`.
  final bool forcePro;

  final _changes = StreamController<bool>.broadcast();
  StreamSubscription<List<PurchaseDetails>>? _purchases;
  bool _isPro = false;

  @override
  bool get isPro => forcePro || _isPro;

  @override
  Stream<bool> get changes => _changes.stream;

  void _set(bool value) {
    if (_isPro == value) return;
    _isPro = value;
    _changes.add(isPro);
    unawaited(_prefs.setBool(_cacheKey, value));
  }

  /// Önbellekteki değeri okur; Play sorgusu arka planda yapılır ki açılış
  /// beklemesin.
  @override
  Future<void> init() async {
    _isPro = await _prefs.getBool(_cacheKey) ?? false;
    unawaited(_refresh());
  }

  Future<void> _refresh() async {
    if (!await _store.isAvailable()) return;
    _purchases = _store.purchaseStream.listen(_onPurchases);
    try {
      final android = _store
          .getPlatformAddition<InAppPurchaseAndroidPlatformAddition>();
      final response = await android.queryPastPurchases();
      if (response.error == null) {
        _set(
          response.pastPurchases.any(
            (p) =>
                ProPlan.fromId(p.productID) != null &&
                p.status != PurchaseStatus.error,
          ),
        );
      }
    } catch (_) {
      // Play'e ulaşılamadı: önbellekteki değer geçerli kalır.
    }
  }

  Future<void> _onPurchases(List<PurchaseDetails> list) async {
    for (final p in list) {
      if (ProPlan.fromId(p.productID) == null) continue;
      if (p.status == PurchaseStatus.purchased ||
          p.status == PurchaseStatus.restored) {
        _set(true);
      }
      if (p.pendingCompletePurchase) await _store.completePurchase(p);
    }
  }

  @override
  Future<List<ProProduct>> products() async {
    if (!await _store.isAvailable()) return const [];
    final response = await _store.queryProductDetails({
      for (final p in ProPlan.values) p.productId,
    });
    return [
      for (final d in response.productDetails)
        if (ProPlan.fromId(d.id) case final plan?)
          ProProduct(plan: plan, price: d.price),
    ]..sort((a, b) => a.plan.index.compareTo(b.plan.index));
  }

  @override
  Future<bool> buy(ProPlan plan) async {
    final response = await _store.queryProductDetails({plan.productId});
    if (response.productDetails.isEmpty) return false;
    // Abonelikler de Play'de "tüketilmeyen" olarak satın alınır.
    return _store.buyNonConsumable(
      purchaseParam: PurchaseParam(
        productDetails: response.productDetails.first,
      ),
    );
  }

  @override
  Future<void> restore() => _store.restorePurchases();

  void dispose() {
    _purchases?.cancel();
    _changes.close();
  }
}
