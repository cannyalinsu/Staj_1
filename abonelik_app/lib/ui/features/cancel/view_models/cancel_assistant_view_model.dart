import 'package:material_ui/material_ui.dart';

import '../../../../data/catalog/popular_services.dart';
import '../../../../data/repositories/subscription_repository.dart';
import '../../../../data/services/letter_service.dart';
import '../../../../data/services/link_service.dart';
import '../../../../domain/models/subscription.dart';
import '../../../../l10n/app_strings.dart';

/// İptal asistanı: kullanıcıyı servisin iptal sayfasına yönlendirir, iptal
/// dilekçesi hazırlar ve "İptal ettim" işaretini koyar. İptali uygulama
/// yapmaz.
class CancelAssistantViewModel extends ChangeNotifier {
  CancelAssistantViewModel({
    required this._repository,
    required this._links,
    required this._letters,
    required this.subscriptionId,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    _load();
  }

  final SubscriptionRepository _repository;
  final LinkService _links;
  final LetterService _letters;
  final DateTime Function() _clock;
  final int subscriptionId;
  bool _disposed = false;

  bool _loading = true;
  bool get loading => _loading;

  Subscription? _subscription;
  Subscription? get subscription => _subscription;

  DateTime get today {
    final now = _clock();
    return DateTime(now.year, now.month, now.day);
  }

  CancelDeadline? get deadline => _subscription?.cancelDeadline(today);

  bool get hasCancelUrl => _subscription?.cancelUrl.trim().isNotEmpty ?? false;

  bool _busy = false;
  bool get busy => _busy;

  Future<void> _load() async {
    final s = await _repository.getById(subscriptionId);
    if (_disposed) return;
    _subscription = s;
    _loading = false;
    notifyListeners();
  }

  Future<bool> openCancelPage() async =>
      hasCancelUrl && await _links.open(_subscription!.cancelUrl);

  Future<bool> openPlay() => _links.open(googlePlaySubscriptionsUrl);

  /// Dilekçeyi PDF olarak oluşturur; dosya yolunu döndürür.
  Future<String?> createLetter({
    required String fullName,
    required String customerNo,
    required String address,
    required AppStrings strings,
  }) async {
    final s = _subscription;
    if (s == null || fullName.trim().isEmpty) return null;
    _setBusy(true);
    try {
      return await _letters.createPdf(
        CancelLetter(
          serviceName: s.name,
          fullName: fullName,
          customerNo: customerNo,
          address: address,
          date: today,
        ),
        strings,
      );
    } finally {
      _setBusy(false);
    }
  }

  /// "İptal ettim": bugünün tarihiyle işaretler.
  Future<void> markCancelled() async {
    final s = _subscription;
    if (s == null || !s.isActive) return;
    _setBusy(true);
    try {
      _subscription = await _repository.save(
        s.copyWith(cancelledAt: () => today),
      );
    } finally {
      _setBusy(false);
    }
  }

  void _setBusy(bool value) {
    _busy = value;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
