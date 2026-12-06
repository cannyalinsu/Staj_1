import 'package:material_ui/material_ui.dart';

import '../../../../data/repositories/ledger.dart';
import '../../../../domain/checks.dart';
import '../../../../domain/models/document.dart';
import '../../../../domain/money.dart';
import '../../../../domain/models/asset.dart';
import '../../../../domain/posting.dart';
import '../../../../domain/tax_rules.dart';

/// Tek belgenin düzenlenen kopyası; kontroller her değişimde yenilenir.
class DocViewModel extends ChangeNotifier {
  DocViewModel(this._ledger, Doc initial) : _doc = initial {
    _refresh();
  }

  final Ledger _ledger;
  Doc _doc;
  List<Issue> _issues = const [];
  bool dirty = false;
  bool busy = false;

  Doc get doc => _doc;
  List<Issue> get issues => _issues;
  bool get isNew => _doc.id == null;
  Role get role => _ledger.role ?? Role.client;

  bool get editable => role == Role.advisor
      ? _doc.status == DocStatus.sent || _doc.status == DocStatus.question
      : isNew || const {DocStatus.draft, DocStatus.question, DocStatus.rejected}.contains(_doc.status);

  List<Entry> get entries => suggestEntries(_doc, _ledger.company(_doc.companyId), config: _ledger.posting);

  /// Aynı anahtarlı diğer belge.
  Doc? get duplicate {
    final key = dupKey(_doc);
    if (key == null) return null;
    return _ledger.docsOf(_doc.companyId).where((o) => o.id != _doc.id && dupKey(o) == key).firstOrNull;
  }

  /// Sınırın üstündeki demirbaş faturası için henüz kart açılmadı.
  bool get needsAsset =>
      !_doc.isSale &&
      _doc.id != null &&
      _doc.category == Category.fixture &&
      _doc.baseTotal > TaxRules.forDate(_doc.date).fixtureLimit &&
      !_ledger.assetsOf(_doc.companyId).any((a) => a.docId == _doc.id);

  Asset get assetDraft => Asset(
    companyId: _doc.companyId,
    name: _doc.partyName ?? 'Demirbaş',
    cost: _doc.baseTotal,
    date: _doc.day,
    life: 5,
    docId: _doc.id,
  );

  double get linesTotal => r2(_doc.lines.fold(0.0, (a, l) => a + l.gross));

  void update(Doc Function(Doc) change, {String? field}) {
    _doc = change(_doc);
    if (field != null && _doc.uncertain.contains(field)) {
      _doc = _doc.copyWith(uncertain: {..._doc.uncertain}..remove(field));
    }
    dirty = true;
    _refresh();
  }

  void setLine(int? index, VatLine? line) {
    final lines = [..._doc.lines];
    if (index == null) {
      if (line != null) lines.add(line);
    } else if (line == null) {
      lines.removeAt(index);
    } else {
      lines[index] = line;
    }
    lines.sort((a, b) => a.rate.compareTo(b.rate));
    update((d) => d.copyWith(lines: lines), field: 'lines');
  }

  void _refresh() {
    _issues = checkDoc(_doc, company: _ledger.company(_doc.companyId), others: _ledger.docsOf(_doc.companyId));
    notifyListeners();
  }

  /// Kaydeder; [status] verilirse durumu da değiştirir.
  Future<void> save({DocStatus? status, String? Function()? note}) async {
    busy = true;
    notifyListeners();
    final id = await _ledger.saveDoc(_doc.copyWith(status: status, note: note));
    _doc = _ledger.doc(id) ?? _doc;
    dirty = false;
    busy = false;
    _refresh();
  }

  Future<void> delete() async {
    if (_doc.id != null) await _ledger.deleteDoc(_doc.id!);
  }
}
