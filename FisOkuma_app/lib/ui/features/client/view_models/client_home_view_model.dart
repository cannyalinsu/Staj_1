import 'package:material_ui/material_ui.dart';

import '../../../../data/repositories/ledger.dart';
import '../../../../domain/models/company.dart';
import '../../../../domain/models/document.dart';
import '../../../../domain/money.dart';

/// Mükellef ana ekranı: belgeler, ay özeti, taslak seçimi.
class ClientHomeViewModel extends ChangeNotifier {
  ClientHomeViewModel(this._ledger, this.companyId) {
    _ledger.addListener(_changed);
  }

  final Ledger _ledger;
  final String companyId;
  final Set<String> selected = {};

  Company get company => _ledger.company(companyId);
  List<Doc> get _all => _ledger.docsOf(companyId);

  /// Müşavirin soru sorduğu ya da reddettiği belgeler.
  List<Doc> get returned =>
      _all.where((d) => d.status == DocStatus.question || d.status == DocStatus.rejected).toList();

  List<Doc> get docs =>
      _all.where((d) => d.status != DocStatus.question && d.status != DocStatus.rejected).toList();

  List<String> get draftIds => [for (final d in _all) if (d.status == DocStatus.draft) d.id!];

  bool get selecting => selected.isNotEmpty;

  ({double total, double vat, double sales, int count, int drafts, int waiting, int approved}) month(DateTime now) {
    final m = _all.where((d) {
      final t = d.date ?? d.createdAt;
      return t.year == now.year && t.month == now.month && d.status != DocStatus.rejected;
    });
    final buys = m.where((d) => !d.isSale);
    return (
      total: r2(buys.fold(0.0, (a, d) => a + (d.total ?? 0))),
      vat: r2(buys.fold(0.0, (a, d) => a + d.vatTotal)),
      sales: r2(m.where((d) => d.isSale).fold(0.0, (a, d) => a + (d.total ?? 0))),
      count: buys.length,
      drafts: m.where((d) => d.status == DocStatus.draft).length,
      waiting: m.where((d) => d.status == DocStatus.sent || d.status == DocStatus.question).length,
      approved: m.where((d) => d.status == DocStatus.approved || d.status == DocStatus.exported).length,
    );
  }

  bool canSelect(Doc d) => d.status == DocStatus.draft;

  void toggle(Doc d) {
    if (!canSelect(d)) return;
    if (!selected.remove(d.id)) selected.add(d.id!);
    notifyListeners();
  }

  void clear() {
    selected.clear();
    notifyListeners();
  }

  Future<int> send({bool allDrafts = false}) async {
    final ids = allDrafts ? draftIds : selected.toList();
    await _ledger.setStatus(ids, DocStatus.sent);
    selected.clear();
    notifyListeners();
    return ids.length;
  }

  void _changed() {
    selected.removeWhere((id) => _ledger.doc(id)?.status != DocStatus.draft);
    notifyListeners();
  }

  @override
  void dispose() {
    _ledger.removeListener(_changed);
    super.dispose();
  }
}
