import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../domain/checks.dart';
import '../../domain/export.dart';
import '../../domain/ids.dart';
import '../../domain/models/asset.dart';
import '../../domain/models/company.dart';
import '../../domain/models/document.dart';
import '../../domain/models/employee.dart';
import '../../domain/models/move.dart';
import '../../domain/posting.dart';
import '../../domain/reminders.dart' as rem;
import '../services/api_auth.dart';
import '../services/api_client.dart';
import '../services/api_store.dart';
import '../services/auth_service.dart';
import '../services/ledger_store.dart';
import '../services/local_files.dart';
import '../services/pdf_service.dart' show clearShared;
import '../services/sqlite_store.dart';
import 'demo_data.dart';

enum Role { client, advisor }

/// Davet kodu kimin için: firmaya mükellef ya da müşavir.
/// Davet kodunu kim kullanacak: mükellef (firmaya), müşavir (mükellefin firmasına) ya da çalışan (büroya; kimlik büronunki).
enum InviteRole { member, advisor, staff }

/// Firmalar, belgeler, demirbaşlar ve ayarlar. Tüm ekranlar bunu dinler.
/// İki kip: bu telefonda (sqlite, deneme) ya da hesapla Mizan sunucusunda ([cloudStore], [ApiStore]).
class Ledger extends ChangeNotifier {
  Ledger(this._local, this._auth, {this._cloudStore}) : _store = _local;

  final SqliteStore _local;
  final AuthService? _auth;
  final LedgerStore Function(AccountUser user)? _cloudStore;
  LedgerStore _store;
  StreamSubscription<void>? _remote;
  List<Company> _companies = [];
  List<Doc> _docs = [];
  List<Asset> _assets = [];
  List<Employee> _employees = [];
  List<Move> _moves = [];
  Map<String, String> _settings = {};
  bool loaded = false;

  /// Açılışta: daha önce hesapla girildiyse bulut kipine geçer.
  Future<void> start() async {
    final mode = (await _local.settings())['mode'];
    final user = _auth?.user;
    final cloudStore = _cloudStore;
    if (mode == 'cloud' && user != null && cloudStore != null) {
      await _use(cloudStore(user));
    } else {
      await load();
    }
  }

  bool get cloud => _store != _local;

  /// Mizan sunucusuna bağlı.
  bool get api => _store is ApiStore;

  /// Mizan sunucusu kimlikleri GUID ister; telefon 20 karakterlik kimlik kullanır.
  String _newId() => _store is ApiStore ? uuid4() : newId();

  /// Belge sunucuya gitmeyi bekliyor (çevrimdışı eklendi).
  bool queued(String id) => switch (_store) {
    final ApiStore s => s.isQueued(id),
    _ => false,
  };

  @visibleForTesting
  LedgerStore get storeForTest => _store;
  String? get uid => _auth?.user?.uid;
  String? get email => _auth?.user?.email;
  String? get userName => _auth?.user?.displayName;

  List<Company> get companies => _companies;
  List<Doc> get docs => _docs;

  Role? get role => switch (_settings['role']) {
    'client' => Role.client,
    'advisor' => Role.advisor,
    _ => null,
  };

  /// Mükellef rolünde kullanılan firma.
  Company? get myCompany {
    final id = _settings['company'];
    return _companies.where((c) => c.id == id).firstOrNull ?? _companies.firstOrNull;
  }

  bool get isDemo => _settings['demo'] == '1';

  /// Bulutta ilk veriler gelmeden boş ekran yerine bekleme gösterilir.
  bool get syncing => switch (_store) {
    final ApiStore s => !s.ready,
    _ => false,
  };

  PostingConfig get posting => PostingConfig(kkegAccount: _settings['kkeg'] ?? '689', cardAccount: _settings['card'] ?? '309');

  Future<void> load() async {
    _companies = await _store.companies();
    _docs = await _store.docs();
    _assets = await _store.assets();
    _employees = [for (final (id, m) in await _store.records('employees')) Employee.fromMap(id, m)];
    _moves = [for (final (id, m) in await _store.records('moves')) Move.fromMap(id, m)];
    _settings = await _store.settings();
    loaded = true;
    notifyListeners();
  }

  Future<void> _use(LedgerStore s) async {
    await _remote?.cancel();
    if (_store != _local) await _store.close();
    _store = s;
    _remote = s.changes.listen((_) => load());
    await load();
  }

  /// Giriş sonrası bulut kipine geçer.
  Future<void> useCloud() async {
    final user = _auth?.user;
    final cloudStore = _cloudStore;
    if (user == null || cloudStore == null) return;
    await _local.setSetting('mode', 'cloud');
    final s = cloudStore(user);
    await _use(s);
    // Sunucuda yalnız mükellef olan (davet koduyla gelen) kullanıcıya rol sorulmaz.
    if (s is ApiStore) {
      await s.firstSync;
      if (role == null && s.memberOnly) await setRole(Role.client);
    }
  }

  /// Çıkış: bu telefondaki kipe döner; bulut verisi silinmez ama telefondaki önbelleği ve paylaşım
  /// dosyaları silinir. Gönderilmemiş değişiklik varsa ([force] değilse) çıkmaz, false döner.
  Future<bool> signOut({bool force = false}) async {
    final s = _store;
    if (!force && s is ApiStore && !await s.flush()) return false;
    await _local.setSetting('mode', null);
    await _use(_local);
    // Sunucu kipinde bu telefondaki kişisel veri ağ isteğinden önce silinir (uygulama arada kapanırsa kalmasın).
    if (s is ApiStore) await s.wipe();
    await _auth?.signOut();
    await clearShared();
    return true;
  }

  /// Oturum sunucuda kapandı (başka cihazdan çıkış, şifre değişikliği). Gönderilmemiş değişiklik yoksa
  /// [signOut] gibi çıkılır. Varsa telefonda bırakılır: aynı hesapla yeniden girilince gönderilir, başka hesapla
  /// girilirse ya da kullanıcı isterse silinir ([leftover], [discardLeftover]). Bekleyen sayısını döndürür.
  Future<int> sessionLost() async {
    final s = _store;
    if (s is! ApiStore || !await s.hasPending) {
      await signOut(force: true);
      return 0;
    }
    await s.release();
    await _local.setSetting('mode', null);
    await _use(_local);
    await _auth?.signOut();
    await clearShared();
    return leftover?.count ?? 0;
  }

  /// Oturumu düşmüş hesabın telefonda bekleyen değişiklikleri (yalnız hesapsız kipte görünür).
  ({String email, int count})? get leftover => cloud ? null : ApiStore.leftoverIn(_settings);

  /// Bekleyen değişiklikleri telefondan siler (gönderilmez).
  Future<void> discardLeftover() async {
    await ApiStore.wipeLocal(_local);
    await load();
  }

  /// Telefonda tutulması gereken görüntü dosyaları: belgelerinkiler ve gönderilmeyi bekleyenler.
  Set<String> get keptImages => {for (final d in _docs) ?d.imagePath, ...ApiStore.imagesIn(_settings)};

  /// Hesabı siler: üye olunan firmalardan çıkar, ayarları ve giriş hesabını siler, telefondaki önbelleği temizler.
  /// Sorumlusu olunan firma varsa önce onların silinmesi istenir (sahipsiz kalmasınlar).
  /// Gönderilen belgeler firmanın kaydıdır (VUK saklama yükümlülüğü), firmada kalır.
  /// Başarılıysa null, değilse kullanıcıya gösterilecek metin.
  Future<String?> deleteAccount(String password) async {
    final s = _store, auth = _auth;
    if (s is ApiStore && auth is ApiAuth) {
      final err = await auth.deleteAccount(password);
      if (err != null) return err;
      await _local.setSetting('mode', null);
      await _use(_local);
      await s.wipe();
      await clearShared();
      return null;
    }
    return 'Hesap yalnız Mizan sunucusuna girildiğinde silinebilir.';
  }

  Company company(String id) => _companies.firstWhere((c) => c.id == id);
  Doc? doc(String id) => _docs.where((d) => d.id == id).firstOrNull;

  /// Firmanın belgeleri, yeniden eskiye.
  List<Doc> docsOf(String companyId) => _docs.where((d) => d.companyId == companyId).toList()..sort(_newestFirst);

  List<Doc> queueOf(String companyId) => docsOf(companyId).where((d) => d.status.inQueue).toList();

  List<Asset> assetsOf(String companyId) =>
      _assets.where((a) => a.companyId == companyId).toList()..sort((a, b) => b.date.compareTo(a.date));

  /// Personel, girişe göre.
  List<Employee> employeesOf(String companyId) =>
      _employees.where((e) => e.companyId == companyId).toList()..sort((a, b) => a.start.compareTo(b.start));

  /// Tahsilat ve ödemeler, yeniden eskiye.
  List<Move> movesOf(String companyId) => _moves.where((m) => m.companyId == companyId).toList()..sort((a, b) => b.date.compareTo(a.date));

  List<Issue> issues(Doc d) => checkDoc(d, company: company(d.companyId), others: _docs.where((o) => o.companyId == d.companyId));

  Future<void> setRole(Role? r) => _set('role', r?.name);

  Future<void> setPosting(PostingConfig c) async {
    await _store.setSetting('kkeg', c.kkegAccount);
    await _set('card', c.cardAccount);
  }

  /// Muhasebe programına aktarım biçimi; ayarlanmamışsa tahmini fiş aktarımı biçimi.
  ExportLayout get exportLayout => ExportLayout.decode(_settings['exportLayout']);

  /// null: varsayılana döner.
  Future<void> setExportLayout(ExportLayout? l) => _set('exportLayout', l?.encode());

  /// Ay sonu ve beyan son günü hatırlatmaları; varsayılan açık.
  bool get remindersOn => _settings['reminders'] != '0';
  Future<void> setRemindersOn(bool on) => _set('reminders', on ? null : '0');

  /// Bildirim izni bir kez sorulur.
  bool get remindersAsked => _settings['remindersAsked'] == '1';
  Future<void> setRemindersAsked() => _set('remindersAsked', '1');

  /// Role göre kurulacak hatırlatmalar (ayar kapalı olsa da hesaplanır; ayarlar ekranı sıradakini gösterir).
  List<rem.Reminder> reminders(DateTime now) => switch (role) {
    Role.advisor => rem.reminders(now: now, advisor: true, docs: _docs),
    Role.client when myCompany != null => rem.reminders(now: now, advisor: false, docs: docsOf(myCompany!.id!)),
    _ => const [],
  };

  /// Yeni firmada bulut üyeliği role göre yazılır (kurallar bunu ister).
  Future<String> saveCompany(Company c, {bool mine = false}) async {
    // Sunucuda kimliği sunucu verir.
    if (_store case final ApiStore s) {
      final id = await s.putCompany(c);
      await load();
      return id;
    }
    var company = c;
    if (c.id == null) {
      final id = newId();
      company = cloud
          ? Company(
              id: id,
              name: c.name,
              taxId: c.taxId,
              bookType: c.bookType,
              hasCar: c.hasCar,
              address: c.address,
              taxOffice: c.taxOffice,
              advisorUid: role == Role.advisor ? uid : null,
              memberUids: role == Role.advisor ? const [] : [uid!],
            )
          : c.copyWith(id: id);
    }
    await _store.saveCompany(company);
    if (mine) await _store.setSetting('company', company.id);
    await load();
    return company.id!;
  }

  /// Sunucuda yalnız büro sahibi silebilir (sunucu da denetler); telefondaki kipte herkes.
  bool canDeleteCompany(Company c) => switch (_store) {
    ApiStore() => isOfficeOwner(c.id!),
    _ => true,
  };

  /// Sunucuda bu firmanın büro sahibi (ekibi yönetir, firmayı siler).
  bool isOfficeOwner(String companyId) => switch (_store) {
    final ApiStore s => s.roleOf(companyId) == 'officeOwner',
    _ => false,
  };

  /// Sahibi olunan bürolar ve çalışanları (yalnız sunucuda).
  Future<List<OfficeTeam>> teams() async => switch (_store) {
    final ApiStore s => s.teams(),
    _ => const <OfficeTeam>[],
  };

  /// Çalışanı bürodan çıkarır; hata metni ya da null.
  Future<String?> removeStaff(String officeId, String staffId) => _apiCall((s) => s.removeStaff(officeId, staffId));

  /// Firmanın bürosundaki çalışanlar ve atanma durumu (yalnız büro sahibine).
  Future<List<StaffMember>> companyStaff(String companyId) async => switch (_store) {
    final ApiStore s => s.companyStaff(companyId),
    _ => const <StaffMember>[],
  };

  /// Firmayı çalışana atar ya da atamayı kaldırır; hata metni ya da null.
  Future<String?> setAssignment(String companyId, String staffId, {required bool assigned}) =>
      _apiCall((s) => s.setAssignment(companyId, staffId, assigned: assigned));

  /// Müşavirin bu firmadan istediği belgeler (yalnız sunucuda; telefondaki kipte boş).
  Future<List<DocRequest>> requests(String companyId) async => switch (_store) {
    final ApiStore s => s.requests(companyId: companyId),
    _ => const <DocRequest>[],
  };

  /// İsteğe yanıt olabilecek belgeler: firmanın sunucuda kimliği bilinen belgeleri, yeniden eskiye (sıradaki ya da
  /// gönderilip kimliği değişmiş eski kayıt seçilmez; liste yenilenince yeni kimlikle gelir).
  List<Doc> answerableDocs(String companyId) => switch (_store) {
    final ApiStore s => [for (final d in docsOf(companyId)) if (s.isOnServer(d.id!)) d],
    _ => const <Doc>[],
  };

  /// Açık isteği belgeyle ve/veya notla yanıtlar; hata metni ya da null.
  Future<String?> answerRequest(DocRequest r, {String? documentId, String? reply}) =>
      _apiCall((s) => s.answerRequest(r, documentId: documentId, reply: reply));

  Future<String?> _apiCall(Future<void> Function(ApiStore s) call) async {
    final s = _store;
    if (s is! ApiStore) return 'Önce hesapla giriş yap.';
    try {
      await call(s);
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  /// Firmayı ve altındaki her şeyi siler; bu telefondaki görselleri de. Başarılıysa null, değilse
  /// kullanıcıya gösterilecek metin (bulutta silme tamamlanmadan telefondaki dosyalara dokunulmaz).
  Future<String?> deleteCompany(String id) async {
    // Sunucuda silinen firmaya gönderilmemiş belge bir daha gönderilemez (görüntüsüyle kaybolur).
    if (docsOf(id).any((d) => queued(d.id!))) return 'Gönderilmeyi bekleyen belgesi olan firma silinemez; önce bağlantı kur.';
    final paths = [for (final d in docsOf(id)) ?d.imagePath];
    try {
      await _store.deleteCompany(id);
    } on ApiException catch (e) {
      await load();
      return e.message;
    } catch (e) {
      debugPrint('firma silme: $e');
      await load();
      return 'Firma silinemedi. İnternet bağlantını kontrol edip tekrar dene.';
    }
    for (final path in paths) {
      await deleteFile(path);
    }
    if (_settings['company'] == id) await _store.setSetting('company', null);
    await load();
    return null;
  }

  Future<String> saveDoc(Doc d) async {
    // Sunucu belge kimliği olarak UUID bekler (tekrar denemede belge çoğalmasın diye kimliği telefon verir).
    final doc = d.id == null ? d.copyWith(id: _newId()) : d;
    final id = await _store.saveDoc(doc);
    await load();
    return id;
  }

  /// Toplu durum değişimi (gönder, onayla, soru sor).
  Future<void> setStatus(Iterable<String> ids, DocStatus status, {String? note}) async {
    for (final id in ids) {
      final d = doc(id);
      if (d == null) continue;
      await _store.saveDoc(d.copyWith(status: status, note: note == null ? null : () => note));
    }
    await load();
  }

  Future<void> deleteDoc(String id) async {
    final d = doc(id);
    if (d != null) await _store.deleteDoc(d);
    await load();
  }

  Future<void> saveAsset(Asset a) async {
    await _store.saveAsset(a.id == null ? a.copyWith(id: _newId()) : a);
    await load();
  }

  Future<void> deleteAsset(Asset a) async {
    await _store.deleteAsset(a);
    await load();
  }

  Future<void> saveEmployee(Employee e) async {
    final x = e.id == null ? e.copyWith(id: _newId()) : e;
    await _store.saveRecord('employees', x.id!, x.toMap());
    await load();
  }

  Future<void> deleteEmployee(Employee e) async {
    await _store.deleteRecord('employees', e.companyId, e.id!);
    await load();
  }

  Future<void> saveMove(Move m) async {
    final x = m.id == null ? m.copyWith(id: _newId()) : m;
    await _store.saveRecord('moves', x.id!, x.toMap());
    await load();
  }

  Future<void> deleteMove(Move m) async {
    await _store.deleteRecord('moves', m.companyId, m.id!);
    await load();
  }

  Future<Uint8List?> image(Doc d) => _store.image(d);

  /// Davet kodu üretir (yalnız bulut kipinde).
  Future<String?> invite(String companyId, InviteRole role) async {
    return switch (_store) {
      // Sunucuda müşavir mükellefi davet eder; mükellefin müşavir bağlaması müşavir panelinden.
      final ApiStore s when role == InviteRole.member => s.createInvite(companyId),
      final ApiStore s when role == InviteRole.staff => s.createStaffInvite(companyId),
      _ => null,
    };
  }

  /// Kodla firmaya katılır; hata metni ya da null.
  Future<String?> join(String code) async {
    final s = _store;
    if (s is ApiStore) {
      try {
        final joined = await s.join(code);
        if (joined.office) {
          await setRole(Role.advisor);
        } else if (role != Role.advisor) {
          await _store.setSetting('company', joined.id);
        }
        await load();
        return null;
      } on ApiException catch (e) {
        return e.message;
      }
    }
    return 'Önce hesapla giriş yap.';
  }

  /// Örnek firmalar ve belgelerle doldurur (yalnız bu telefonda).
  Future<void> startDemo(Role r) async {
    await ApiStore.wipeLocal(_local); // bekleyen sunucu değişikliklerinin görüntü dosyaları da gitsin
    await _local.clear();
    await seedDemo(_local, DateTime.now());
    await _local.setSetting('demo', '1');
    await _local.setSetting('role', r.name);
    await _use(_local);
  }

  /// Bu telefondaki veriyi siler; bulut kipindeyse çıkış yapar.
  Future<void> reset() async {
    if (cloud) {
      // Gönderilmemiş değişiklik varsa çıkış yapılmaz (önbellek silinince kaybolurlar).
      await signOut();
      return;
    }
    await ApiStore.wipeLocal(_local);
    await _local.clear();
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

  @override
  void dispose() {
    _remote?.cancel();
    super.dispose();
  }
}

int _newestFirst(Doc a, Doc b) {
  final c = b.day.compareTo(a.day);
  return c != 0 ? c : b.createdAt.compareTo(a.createdAt);
}
