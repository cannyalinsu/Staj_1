import 'package:material_ui/material_ui.dart';

import '../../../../data/repositories/subscription_repository.dart';
import '../../../../data/repositories/usage_repository.dart';
import '../../../../domain/models/subscription.dart';
import '../../../../domain/models/usage_check.dart';
import '../../../core/view_models/preferences.dart';

/// Abonelikler sekmesi: aktifler (en pahalı üstte) ve iptal edilenler.
class SubscriptionsViewModel extends ChangeNotifier {
  SubscriptionsViewModel({
    required this._repository,
    required this._preferences,
    this._usage,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    _repository.addListener(load);
    _usage?.addListener(load);
    _preferences.addListener(_sort);
    load();
  }

  final SubscriptionRepository _repository;
  final Preferences _preferences;
  final UsageRepository? _usage;
  Map<int, UsageCheck> _latest = const {};
  final DateTime Function() _clock;
  bool _disposed = false;

  List<Subscription> _all = const [];
  bool _loading = true;
  bool get loading => _loading;
  bool get isEmpty => _all.isEmpty;

  List<Subscription> _active = const [];
  List<Subscription> _cancelled = const [];
  List<Subscription> _ended = const [];

  /// Bütün taksitleri ödenmiş alışverişler.
  List<Subscription> get ended => _ended;

  /// Aktifler: önce ana para birimindekiler, aylık maliyeti yüksek olan üstte.
  List<Subscription> get active => _active;

  /// İptal edilenler, en yeni üstte.
  List<Subscription> get cancelled => _cancelled;

  DateTime nextPayment(Subscription s) => s.nextPayment(_clock());

  int paidInstallments(Subscription s) => s.paidInstallments(_clock());

  /// Son değer kontrolünde (bu ay ya da geçen ay) hiç kullanılmadı denmiş.
  bool isUnused(Subscription s) {
    final check = _latest[s.id];
    if (check == null || !check.unused || !s.isActive) return false;
    final now = _clock();
    final months =
        (now.year - check.month.year) * 12 + now.month - check.month.month;
    return months <= 1;
  }

  Future<void> load() async {
    final all = await _repository.getAll();
    final latest = await _usage?.latestBySubscription() ?? const {};
    if (_disposed) return;
    _all = all;
    _latest = latest;
    _loading = false;
    _sort();
  }

  void _sort() {
    final main = _preferences.mainCurrency;
    final now = _clock();
    _ended = _all.where((s) => s.isActive && s.hasEnded(now)).toList();
    _active = _all.where((s) => s.isActive && !s.hasEnded(now)).toList()
      ..sort((a, b) {
        final aMain = a.currency == main ? 0 : 1;
        final bMain = b.currency == main ? 0 : 1;
        if (aMain != bMain) return aMain - bMain;
        return b.monthlyCostMinor.compareTo(a.monthlyCostMinor);
      });
    _cancelled = _all.where((s) => !s.isActive).toList()
      ..sort((a, b) => b.cancelledAt!.compareTo(a.cancelledAt!));
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _repository.removeListener(load);
    _usage?.removeListener(load);
    _preferences.removeListener(_sort);
    super.dispose();
  }
}
