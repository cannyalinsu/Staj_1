import 'package:material_ui/material_ui.dart';

import '../../../../data/repositories/subscription_repository.dart';
import '../../../../domain/models/savings.dart';
import '../../../core/view_models/preferences.dart';

/// Tasarruf sekmesi: iptal edilenlerden oluşan "tasarruf fişi".
class SavingsViewModel extends ChangeNotifier {
  SavingsViewModel({
    required this._repository,
    required this._preferences,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    _repository.addListener(load);
    _preferences.addListener(notifyListeners);
    load();
  }

  final SubscriptionRepository _repository;
  final Preferences _preferences;
  final DateTime Function() _clock;
  bool _disposed = false;

  bool _loading = true;
  bool get loading => _loading;

  SavingsSummary _summary = SavingsSummary(const []);
  SavingsSummary get summary => _summary;

  String get mainCurrency => _preferences.mainCurrency;
  DateTime get today => _clock();

  Future<void> load() async {
    final all = await _repository.getAll();
    if (_disposed) return;
    _summary = SavingsSummary(all);
    _loading = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _repository.removeListener(load);
    _preferences.removeListener(notifyListeners);
    super.dispose();
  }
}
