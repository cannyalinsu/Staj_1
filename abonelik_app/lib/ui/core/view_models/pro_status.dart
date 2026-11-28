import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../data/services/entitlement_service.dart';
import '../../../routing/routes.dart';

/// Uygulama geneli Pro durumu ve satın alma ekranının verisi.
class ProStatus extends ChangeNotifier {
  ProStatus({required this._entitlements}) {
    _sub = _entitlements.changes.listen((_) => notifyListeners());
  }

  /// Ücretsiz sürümde en fazla bu kadar aktif abonelik.
  static const freeLimit = 7;

  final EntitlementService _entitlements;
  late final StreamSubscription<bool> _sub;

  bool get isPro => _entitlements.isPro;

  /// [activeCount] aktif abonelik varken bir tane daha eklenebilir mi.
  bool canAdd(int activeCount) => isPro || activeCount < freeLimit;

  List<ProProduct> _products = const [];
  List<ProProduct> get products => _products;

  bool _loadingProducts = false;
  bool get loadingProducts => _loadingProducts;

  bool _busy = false;
  bool get busy => _busy;

  Future<void> loadProducts() async {
    _loadingProducts = true;
    notifyListeners();
    try {
      _products = await _entitlements.products();
    } catch (_) {
      _products = const [];
    } finally {
      _loadingProducts = false;
      notifyListeners();
    }
  }

  /// Satın almayı başlatır; başlatılamadıysa `false`.
  Future<bool> buy(ProPlan plan) => _run(() => _entitlements.buy(plan));

  Future<void> restore() => _run(() async {
    await _entitlements.restore();
    return true;
  });

  Future<bool> _run(Future<bool> Function() action) async {
    _busy = true;
    notifyListeners();
    try {
      return await action();
    } catch (_) {
      return false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}

/// Pro ise `true`; değilse Pro ekranını açar ve `false` döner.
bool requirePro(BuildContext context) {
  if (context.read<ProStatus>().isPro) return true;
  context.push(Routes.pro);
  return false;
}
