import 'package:material_ui/material_ui.dart';

import '../../../../data/repositories/subscription_repository.dart';
import '../../../../domain/models/price_history.dart';

/// Zam radarı: son 12 ayda fiyatı artan abonelikler.
class PriceRadarViewModel extends ChangeNotifier {
  PriceRadarViewModel({required this._repository, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now {
    _repository.addListener(load);
    load();
  }

  final SubscriptionRepository _repository;
  final DateTime Function() _clock;
  bool _disposed = false;

  bool _loading = true;
  bool get loading => _loading;

  List<PriceTrend> _increases = const [];

  /// En çok zamlanan önce.
  List<PriceTrend> get increases => _increases;

  /// Zamların yıllık etkisi, para birimine göre (kuruş).
  Map<String, double> get yearlyCost {
    final result = <String, double>{};
    for (final t in _increases) {
      final c = t.subscription.currency;
      result[c] = (result[c] ?? 0) + t.extraPerYear;
    }
    return result;
  }

  Future<void> load() async {
    final all = await _repository.getAll();
    final history = await _repository.allAmountHistory();
    if (_disposed) return;
    final now = _clock();
    final today = DateTime(now.year, now.month, now.day);
    _increases = [
      for (final s in all)
        if (PriceTrend.of(s, history[s.id] ?? const [], today) case final t?
            when t.increased)
          t,
    ]..sort((a, b) => b.percent.compareTo(a.percent));
    _loading = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _repository.removeListener(load);
    super.dispose();
  }
}
