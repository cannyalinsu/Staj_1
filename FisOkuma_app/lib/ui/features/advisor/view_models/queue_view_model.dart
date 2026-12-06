import 'package:material_ui/material_ui.dart';

import '../../../../data/repositories/ledger.dart';
import '../../../../domain/checks.dart';
import '../../../../domain/models/company.dart';
import '../../../../domain/models/document.dart';
import '../../../../domain/money.dart';

/// Bir mükellefin kontrol kuyruğu: belge başına en ağır sorun, seçim, toplu onay.
class QueueViewModel extends ChangeNotifier {
  QueueViewModel(this._ledger, this.companyId) {
    _ledger.addListener(_changed);
  }

  final Ledger _ledger;
  final String companyId;
  final Set<String> selected = {};

  Company get company => _ledger.company(companyId);
  List<Doc> get queue => _ledger.queueOf(companyId);
  bool get selecting => selected.isNotEmpty;

  (Level, String) reason(Doc d) => headline(d, _ledger.issues(d));

  /// Hata ya da uyarısı olmayan belgeler.
  List<String> get readyIds => [
    for (final d in queue)
      if (!_ledger.issues(d).any((i) => i.level != Level.info)) d.id!,
  ];

  double get selectedTotal => r2(queue.where((d) => selected.contains(d.id)).fold(0.0, (a, d) => a + (d.total ?? 0)));

  void toggle(Doc d) {
    if (!selected.remove(d.id)) selected.add(d.id!);
    notifyListeners();
  }

  void selectReady() {
    selected
      ..clear()
      ..addAll(readyIds);
    notifyListeners();
  }

  void clear() {
    selected.clear();
    notifyListeners();
  }

  Future<int> approveSelected() async {
    final ids = selected.toList();
    await _ledger.setStatus(ids, DocStatus.approved);
    selected.clear();
    notifyListeners();
    return ids.length;
  }

  void _changed() {
    final ids = {for (final d in queue) d.id};
    selected.removeWhere((id) => !ids.contains(id));
    notifyListeners();
  }

  @override
  void dispose() {
    _ledger.removeListener(_changed);
    super.dispose();
  }
}
