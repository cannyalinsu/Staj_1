import 'package:material_ui/material_ui.dart';

import '../../../../data/repositories/subscription_repository.dart';
import '../../../../domain/models/subscription.dart';
import '../../../../utils/money.dart';

/// Ödeme döngüsü için hazır seçenekler.
enum CyclePreset { weekly, monthly, yearly, custom }

/// Abonelik ekleme/düzenleme ekranı.
class EditViewModel extends ChangeNotifier {
  EditViewModel({
    required this._repository,
    required String defaultCurrency,
    required this.locale,
    this.subscriptionId,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    final now = _clock();
    _startDate = DateTime(now.year, now.month, now.day);
    _currency = defaultCurrency;
    _load();
  }

  final SubscriptionRepository _repository;
  final DateTime Function() _clock;

  /// Düzenlenen kayıt; yeni abonelikse `null`.
  final int? subscriptionId;
  bool get isNew => subscriptionId == null;

  bool _loading = true;
  bool get loading => _loading;

  /// Düzenlenecek kayıt bulunamadı (silinmiş olabilir).
  bool _missing = false;
  bool get missing => _missing;

  bool _disposed = false;

  String name = '';
  String amountText = '';
  String note = '';

  late String _currency;
  String get currency => _currency;

  CycleUnit _cycleUnit = CycleUnit.month;
  CycleUnit get cycleUnit => _cycleUnit;
  int _cycleCount = 1;
  int get cycleCount => _cycleCount;
  bool _customCycle = false;

  late DateTime _startDate;
  DateTime get startDate => _startDate;

  SubscriptionCategory _category = SubscriptionCategory.other;
  SubscriptionCategory get category => _category;

  int _colorIndex = 0;
  int get colorIndex => _colorIndex;

  int? _remindDaysBefore = 1;
  int? get remindDaysBefore => _remindDaysBefore;

  DateTime? _cancelledAt;

  /// Kullanıcı bu aboneliği iptal ettiğini işaretlemiş mi.
  bool get isCancelled => _cancelledAt != null;

  /// Kayıt denendi mi (hata mesajları ancak o zaman görünür).
  bool _submitted = false;
  bool _saving = false;
  bool get saving => _saving;

  /// Ad ve tutar alanlarına ilk değer (düzenlemede yüklenince dolar).
  String initialName = '';
  String initialAmount = '';
  String initialNote = '';

  /// Tutar düzenleme alanına hangi dilin ondalık ayracıyla yazılsın.
  final String locale;

  CyclePreset get preset {
    if (_customCycle || _cycleCount != 1 || _cycleUnit == CycleUnit.day) {
      return CyclePreset.custom;
    }
    return switch (_cycleUnit) {
      CycleUnit.week => CyclePreset.weekly,
      CycleUnit.year => CyclePreset.yearly,
      _ => CyclePreset.monthly,
    };
  }

  String? get nameError => _submitted && name.trim().isEmpty ? 'name' : null;

  String? get amountError =>
      _submitted && parseMoney(amountText) == null ? 'amount' : null;

  /// Önizleme için: bugünden sonraki ilk ödeme.
  DateTime get nextPayment => _draft(amountMinor: 0).nextPayment(_clock());

  Future<void> _load() async {
    final id = subscriptionId;
    if (id != null) {
      final s = await _repository.getById(id);
      if (_disposed) return;
      if (s == null) {
        _missing = true;
      } else {
        name = initialName = s.name;
        amountText = initialAmount = editableMoney(s.amountMinor, locale);
        note = initialNote = s.note;
        _currency = s.currency;
        _cycleUnit = s.cycleUnit;
        _cycleCount = s.cycleCount;
        _customCycle = preset == CyclePreset.custom;
        _startDate = s.startDate;
        _category = s.category;
        _colorIndex = s.colorIndex;
        _remindDaysBefore = s.remindDaysBefore;
        _cancelledAt = s.cancelledAt;
      }
    } else {
      // Yeni kayıtta renk sırayla dağılsın ki liste renkli olsun.
      final all = await _repository.getAll();
      if (_disposed) return;
      _colorIndex = all.length % 8;
    }
    _loading = false;
    notifyListeners();
  }

  void setName(String value) {
    name = value;
    if (_submitted) notifyListeners();
  }

  void setAmount(String value) {
    amountText = value;
    if (_submitted) notifyListeners();
  }

  void setNote(String value) => note = value;

  void setCurrency(String value) {
    _currency = value;
    notifyListeners();
  }

  void setPreset(CyclePreset value) {
    switch (value) {
      case CyclePreset.weekly:
        _customCycle = false;
        _cycleUnit = CycleUnit.week;
        _cycleCount = 1;
      case CyclePreset.monthly:
        _customCycle = false;
        _cycleUnit = CycleUnit.month;
        _cycleCount = 1;
      case CyclePreset.yearly:
        _customCycle = false;
        _cycleUnit = CycleUnit.year;
        _cycleCount = 1;
      case CyclePreset.custom:
        _customCycle = true;
    }
    notifyListeners();
  }

  void setCycleCount(int value) {
    _cycleCount = value.clamp(1, 99);
    notifyListeners();
  }

  void setCycleUnit(CycleUnit value) {
    _cycleUnit = value;
    notifyListeners();
  }

  void setStartDate(DateTime value) {
    _startDate = DateTime(value.year, value.month, value.day);
    notifyListeners();
  }

  void setCategory(SubscriptionCategory value) {
    _category = value;
    notifyListeners();
  }

  void setColor(int value) {
    _colorIndex = value;
    notifyListeners();
  }

  void setReminder(int? daysBefore) {
    _remindDaysBefore = daysBefore;
    notifyListeners();
  }

  Subscription _draft({required int amountMinor}) => Subscription(
    id: subscriptionId,
    name: name.trim(),
    amountMinor: amountMinor,
    currency: _currency,
    cycleUnit: _cycleUnit,
    cycleCount: _cycleCount,
    startDate: _startDate,
    category: _category,
    colorIndex: _colorIndex,
    remindDaysBefore: _remindDaysBefore,
    note: note.trim(),
    cancelledAt: _cancelledAt,
  );

  /// İptal edildi olarak işaretleyip kaydeder (bugünün tarihiyle).
  Future<bool> markCancelled() {
    final now = _clock();
    return _saveWithCancelled(DateTime(now.year, now.month, now.day));
  }

  /// İptal işaretini kaldırıp kaydeder.
  Future<bool> reactivate() => _saveWithCancelled(null);

  /// Kayıt geçersizse iptal durumu eski haline döner.
  Future<bool> _saveWithCancelled(DateTime? value) async {
    final previous = _cancelledAt;
    _cancelledAt = value;
    final ok = await save();
    if (!ok) _cancelledAt = previous;
    return ok;
  }

  /// Geçerliyse kaydeder ve `true` döner; değilse hataları gösterir.
  Future<bool> save() async {
    _submitted = true;
    final amount = parseMoney(amountText);
    if (name.trim().isEmpty || amount == null) {
      notifyListeners();
      return false;
    }
    if (_saving) return false;
    _saving = true;
    notifyListeners();
    try {
      await _repository.save(_draft(amountMinor: amount));
      return true;
    } finally {
      _saving = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> delete() async {
    final id = subscriptionId;
    if (id != null) await _repository.delete(id);
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
