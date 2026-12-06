import 'package:material_ui/material_ui.dart';

import '../../domain/checks.dart';
import '../../domain/models/company.dart';
import '../../domain/models/document.dart';
import '../../domain/posting.dart';
import '../services/ledger_store.dart';
import 'demo_data.dart';

enum Role { client, advisor }

/// Firmalar, belgeler ve ayarlar. Tüm ekranlar bunu dinler.
class Ledger extends ChangeNotifier {
  Ledger(this._store);

  final LedgerStore _store;
  List<Company> _companies = [];
  List<Doc> _docs = [];
  Map<String, String> _settings = {};
  bool loaded = false;

  List<Company> get companies => _companies;
  List<Doc> get docs => _docs;

  Role? get role => switch (_settings['role']) {
    'client' => Role.client,
    'advisor' => Role.advisor,
    _ => null,
  };

  /// Mükellef rolünde kullanılan firma.
  Company? get myCompany {
    final id = int.tryParse(_settings['company'] ?? '');
    return _companies.where((c) => c.id == id).firstOrNull ?? _companies.firstOrNull;
  }

  bool get isDemo => _settings['demo'] == '1';

  PostingConfig get posting => PostingConfig(
    kkegAccount: _settings['kkeg'] ?? '689',
    cardAccount: _settings['card'] ?? '309',
  );

  Future<void> load() async {
    _companies = await _store.companies();
    _docs = await _store.docs();
    _settings = await _store.settings();
    loaded = true;
    notifyListeners();
  }

  Company company(int id) => _companies.firstWhere((c) => c.id == id);
  Doc? doc(int id) => _docs.where((d) => d.id == id).firstOrNull;

  /// Firmanın belgeleri, yeniden eskiye.
  List<Doc> docsOf(int companyId) =>
      _docs.where((d) => d.companyId == companyId).toList()..sort(_newestFirst);

  List<Doc> queueOf(int companyId) => docsOf(companyId).where((d) => d.status.inQueue).toList();

  List<Issue> issues(Doc d) =>
      checkDoc(d, company: company(d.companyId), others: _docs.where((o) => o.companyId == d.companyId));

  Future<void> setRole(Role? r) => _set('role', r?.name);

  Future<void> setPosting(PostingConfig c) async {
    await _store.setSetting('kkeg', c.kkegAccount);
    await _set('card', c.cardAccount);
  }

  Future<int> saveCompany(Company c, {bool mine = false}) async {
    final id = await _store.saveCompany(c);
    if (mine) await _store.setSetting('company', '$id');
    await load();
    return id;
  }

  Future<int> saveDoc(Doc d) async {
    final id = await _store.saveDoc(d);
    await load();
    return id;
  }

  /// Toplu durum değişimi (gönder, onayla, soru sor).
  Future<void> setStatus(Iterable<int> ids, DocStatus status, {String? note}) async {
    for (final id in ids) {
      final d = doc(id);
      if (d == null) continue;
      await _store.saveDoc(d.copyWith(status: status, note: note == null ? null : () => note));
    }
    await load();
  }

  Future<void> deleteDoc(int id) async {
    await _store.deleteDoc(id);
    await load();
  }

  /// Örnek firmalar ve belgelerle doldurur.
  Future<void> startDemo(Role r) async {
    await _store.clear();
    await seedDemo(_store, DateTime.now());
    await _store.setSetting('demo', '1');
    await _store.setSetting('role', r.name);
    await load();
  }

  Future<void> reset() async {
    await _store.clear();
    await load();
  }

  Future<void> _set(String k, String? v) async {
    await _store.setSetting(k, v);
    if (v == null) {
      _settings.remove(k);
    } else {
      _settings[k] = v;
    }
    notifyListeners();
  }
}

int _newestFirst(Doc a, Doc b) {
  final da = a.date ?? a.createdAt, db = b.date ?? b.createdAt;
  final c = db.compareTo(da);
  return c != 0 ? c : b.createdAt.compareTo(a.createdAt);
}
