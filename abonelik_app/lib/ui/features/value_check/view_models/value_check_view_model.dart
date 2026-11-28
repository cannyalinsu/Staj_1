import 'package:material_ui/material_ui.dart';

import '../../../../data/repositories/subscription_repository.dart';
import '../../../../data/repositories/usage_repository.dart';
import '../../../../domain/models/subscription.dart';
import '../../../../domain/models/usage_check.dart';

/// Aylık değer kontrolü: bu ay henüz sorulmamış her abonelik için kullanım
/// sıklığı ve karar (Kalsın / Düşüneyim / İptal et).
class ValueCheckViewModel extends ChangeNotifier {
  ValueCheckViewModel({
    required this._subscriptions,
    required this._usage,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    _load();
  }

  final SubscriptionRepository _subscriptions;
  final UsageRepository _usage;
  final DateTime Function() _clock;
  bool _disposed = false;

  bool _loading = true;
  bool get loading => _loading;

  List<Subscription> _queue = const [];
  int _index = 0;
  UsageBucket? _bucket;
  bool _saving = false;
  final List<(Subscription, UsageDecision)> _decisions = [];

  /// Bu ayın ilk günü.
  DateTime get month {
    final now = _clock();
    return DateTime(now.year, now.month);
  }

  int get total => _queue.length;
  int get index => _index;
  bool get done => _index >= _queue.length;
  Subscription? get current => done ? null : _queue[_index];
  UsageBucket? get bucket => _bucket;
  bool get canDecide => _bucket != null && !_saving;

  /// Bu oturumda verilen kararlar, sırayla.
  List<(Subscription, UsageDecision)> get decisions =>
      List.unmodifiable(_decisions);

  /// Seçilen sıklığa göre aylık maliyetin kullanım başına düşen kısmı
  /// (kuruş). Seçim yoksa ya da hiç kullanılmadıysa `null`.
  double? get perUseMinor {
    final s = current;
    final b = _bucket;
    if (s == null || b == null || b.uses == 0) return null;
    return s.monthlyCostMinor / b.uses;
  }

  /// "İptal et" denenlerin yıllık maliyeti, para birimine göre.
  Map<String, double> get cancelYearly {
    final result = <String, double>{};
    for (final (s, d) in _decisions) {
      if (d == UsageDecision.cancel) {
        result[s.currency] = (result[s.currency] ?? 0) + s.yearlyCostMinor;
      }
    }
    return result;
  }

  /// Hiç iptal kararı yokken "0" hangi para birimiyle yazılsın.
  String get currencyHint => _queue.isEmpty ? 'EUR' : _queue.first.currency;

  List<Subscription> get toCancel => [
    for (final (s, d) in _decisions)
      if (d == UsageDecision.cancel) s,
  ];

  Future<void> _load() async {
    final all = await _subscriptions.getAll();
    final checked = await _usage.getForMonth(month);
    if (_disposed) return;
    final done = {for (final c in checked) c.subscriptionId};
    _queue =
        all.where((s) => needsUsageCheck(s) && !done.contains(s.id)).toList()
          ..sort((a, b) => b.monthlyCostMinor.compareTo(a.monthlyCostMinor));
    _loading = false;
    notifyListeners();
  }

  void pick(UsageBucket bucket) {
    _bucket = bucket;
    notifyListeners();
  }

  /// Kararı kaydeder ve sıradaki aboneliğe geçer.
  Future<void> decide(UsageDecision decision) async {
    final s = current;
    final b = _bucket;
    if (s == null || b == null || _saving) return;
    _saving = true;
    notifyListeners();
    try {
      await _usage.save(
        UsageCheck(
          subscriptionId: s.id!,
          month: month,
          bucket: b,
          decision: decision,
        ),
      );
      _decisions.add((s, decision));
      _index++;
      _bucket = null;
    } finally {
      _saving = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
