import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../../domain/ids.dart';
import '../../domain/models/asset.dart';
import '../../domain/models/company.dart';
import '../../domain/models/document.dart';
import 'image_codec.dart';
import 'ledger_store.dart';

enum InviteRole { member, advisor }

/// Bulut deposu. Dinleyiciler önbelleği güncel tutar; yazmalar beklenmez
/// (çevrimdışıyken Firestore yerelde tutar, bağlantı gelince gönderir).
class FirestoreStore implements LedgerStore {
  FirestoreStore(this.uid, {FirebaseFirestore? db}) : _db = db ?? FirebaseFirestore.instance {
    _subs.add(_users.doc(uid).snapshots().listen((s) {
      _settings = {for (final e in (s.data() ?? const {}).entries) e.key: '${e.value}'};
      _ready['user'] = true;
      _emit();
    }, onError: _log));
    for (final q in [
      _companies.where('advisorUid', isEqualTo: uid),
      _companies.where('memberUids', arrayContains: uid),
    ]) {
      final key = 'c${_subs.length}';
      _subs.add(q.snapshots().listen((s) {
        for (final c in s.docChanges) {
          if (c.type == DocumentChangeType.removed) {
            _companyMap.remove(c.doc.id);
          } else {
            _companyMap[c.doc.id] = Company.fromMap(c.doc.id, c.doc.data()!);
          }
        }
        _ready[key] = true;
        _syncCompanies();
        _emit();
      }, onError: _log));
    }
  }

  final String uid;
  final FirebaseFirestore _db;
  final _changes = StreamController<void>.broadcast();
  final _subs = <StreamSubscription<Object?>>[];
  final _companySubs = <String, List<StreamSubscription<Object?>>>{};
  final _companyMap = <String, Company>{};
  final _docMap = <String, Map<String, Doc>>{};

  /// Görselin bu telefondaki yolu; buluta yazılmaz (cihazın klasör yapısını ve kullanıcıyı ele verir).
  final _localPaths = <String, String>{};
  final _assetMap = <String, Map<String, Asset>>{};

  /// tür → firma → kimlik → veri
  final _recordMap = {for (final k in recordKinds) k: <String, Map<String, Map<String, Object?>>>{}};
  final _ready = <String, bool>{};
  final _retries = <String, int>{};
  Map<String, String> _settings = {};

  CollectionReference<Map<String, dynamic>> get _companies => _db.collection('companies');
  CollectionReference<Map<String, dynamic>> get _users => _db.collection('users');
  CollectionReference<Map<String, dynamic>> get _invites => _db.collection('invites');
  CollectionReference<Map<String, dynamic>> _docsOf(String cid) => _companies.doc(cid).collection('docs');
  CollectionReference<Map<String, dynamic>> _assetsOf(String cid) => _companies.doc(cid).collection('assets');

  /// İlk anlık görüntüler geldi mi (kullanıcı + iki firma sorgusu).
  bool get ready => _ready.length >= 3;

  void _emit() {
    if (!_changes.isClosed) _changes.add(null);
  }

  void _log(Object e) => debugPrint('firestore: $e');

  /// Görünen firmalar değişince belge ve demirbaş dinleyicilerini ekle/kaldır.
  void _syncCompanies() {
    for (final id in _companySubs.keys.where((id) => !_companyMap.containsKey(id)).toList()) {
      for (final s in _companySubs.remove(id)!) {
        s.cancel();
      }
      _docMap.remove(id);
      _assetMap.remove(id);
      for (final m in _recordMap.values) {
        m.remove(id);
      }
    }
    for (final id in _companyMap.keys.where((id) => !_companySubs.containsKey(id))) {
      // Yeni açılan firma sunucuya ulaşmadan dinlenirse kurallar reddeder; biraz sonra yeniden dene.
      void retry(Object e) {
        _log(e);
        final subs = _companySubs.remove(id);
        if (subs == null) return;
        for (final s in subs) {
          s.cancel();
        }
        final wait = Duration(seconds: (_retries[id] = (_retries[id] ?? 0) + 1).clamp(1, 30) * 2);
        Timer(wait, () {
          if (!_changes.isClosed) _syncCompanies();
        });
      }

      void ok() => _retries.remove(id);
      _companySubs[id] = [
        _docsOf(id).snapshots().listen((s) {
          ok();
          // Firma kimliği belgenin içinden değil yolundan alınır (başka firmaya kayıt sızmasın).
          _docMap[id] = {for (final d in s.docs) d.id: Doc.fromMap(d.id, {...d.data(), 'companyId': id, 'imagePath': _localPaths[d.id]})};
          _emit();
        }, onError: retry),
        _assetsOf(id).snapshots().listen((s) {
          _assetMap[id] = {for (final d in s.docs) d.id: Asset.fromMap(d.id, {...d.data(), 'companyId': id})};
          _emit();
        }, onError: retry),
        for (final k in recordKinds)
          _companies.doc(id).collection(k).snapshots().listen((s) {
            _recordMap[k]![id] = {for (final d in s.docs) d.id: {...d.data(), 'companyId': id}};
            _emit();
          }, onError: retry),
      ];
    }
  }

  void _write(Future<void> f) => f.catchError((Object e) {
    failedWrites++;
    _log(e);
  });

  /// Sunucunun reddettiği yazma sayısı (kurallar ya da bağlantı); teşhis ve testler için.
  int failedWrites = 0;

  @override
  Stream<void> get changes => _changes.stream;

  @override
  Future<List<Company>> companies() async => _companyMap.values.toList()..sort((a, b) => a.name.compareTo(b.name));

  @override
  Future<void> saveCompany(Company c) async {
    final known = _companyMap[c.id];
    if (known == null) {
      _write(_companies.doc(c.id).set(c.toMap()));
    } else {
      // Üyelik alanları yalnız davetle değişir.
      _write(_companies.doc(c.id).update({'name': c.name, 'taxId': c.taxId, 'bookType': c.bookType.name, 'hasCar': c.hasCar, 'address': c.address, 'taxOffice': c.taxOffice}));
    }
    _companyMap[c.id!] = c;
    _syncCompanies();
  }

  @override
  Future<List<Doc>> docs() async => [for (final m in _docMap.values) ...m.values];

  @override
  Future<void> saveDoc(Doc d) async {
    var doc = d;
    final path = d.imagePath;
    if (path != null) _localPaths[d.id!] = path;
    if (!d.hasImage && path != null && File(path).existsSync()) {
      final bytes = await compressForCloud(path);
      if (bytes != null) {
        final ref = _docsOf(d.companyId).doc(d.id);
        // Telefondaki kopya yalnız sunucu görseli kabul edince silinir; reddederse (kurallar, App Check)
        // kopya kalır ve belge "görsel yok" olarak düzeltilir. Uygulama onaydan önce kapanırsa kopya
        // telefonda kalır (kaybolmaz), yazma Firestore'un kalıcı kuyruğunda bekler.
        ref.collection('files').doc('image').set({'data': Blob(bytes), 'at': FieldValue.serverTimestamp()}).then(
          (_) async {
            if (_localPaths[d.id] == path) _localPaths.remove(d.id);
            final cur = _docMap[d.companyId]?[d.id];
            if (cur?.imagePath == path) _docMap[d.companyId]![d.id!] = cur!.copyWith(imagePath: () => null);
            final f = File(path);
            if (await f.exists()) await f.delete();
          },
          onError: (Object e) {
            failedWrites++;
            _log(e);
            final cur = _docMap[d.companyId]?[d.id];
            if (cur != null) _docMap[d.companyId]![d.id!] = cur.copyWith(hasImage: false);
            _write(ref.update({'hasImage': false}));
          },
        );
        doc = d.copyWith(hasImage: true);
      }
    }
    (_docMap[d.companyId] ??= {})[d.id!] = doc;
    _write(_docsOf(d.companyId).doc(d.id).set(doc.toMap()..remove('imagePath')));
  }

  @override
  Future<void> deleteDoc(Doc d) async {
    _docMap[d.companyId]?.remove(d.id);
    if (d.hasImage) _write(_docsOf(d.companyId).doc(d.id).collection('files').doc('image').delete());
    _write(_docsOf(d.companyId).doc(d.id).delete());
  }

  /// Firestore alt koleksiyonları kendiliğinden silmez; hepsi tek tek silinir.
  /// Sıra önemli: kurallar her silmede firmayı okur, firma en son silinir. Liste sunucudan alınır
  /// (çevrimdışıysa hata: eksik silme olmasın). Sunucu bir silmeyi reddederse ya da süre dolarsa hata fırlatır;
  /// çağıran o zaman telefondaki dosyalara dokunmaz.
  @override
  Future<void> deleteCompany(String id) async {
    const server = GetOptions(source: Source.server);
    final c = _companies.doc(id);
    final children = <Future<void>>[];
    for (final d in (await c.collection('docs').get(server)).docs) {
      for (final f in (await d.reference.collection('files').get(server)).docs) {
        children.add(f.reference.delete());
      }
      children.add(d.reference.delete());
    }
    for (final sub in ['assets', ...recordKinds]) {
      for (final r in (await c.collection(sub).get(server)).docs) {
        children.add(r.reference.delete());
      }
    }
    final all = [...children, c.delete()];
    await Future.wait(all).timeout(const Duration(seconds: 30));
    _companyMap.remove(id);
    _syncCompanies();
    _docMap.remove(id);
    _assetMap.remove(id);
    for (final m in _recordMap.values) {
      m.remove(id);
    }
    _emit();
  }

  @override
  Future<List<Asset>> assets() async => [for (final m in _assetMap.values) ...m.values];

  @override
  Future<void> saveAsset(Asset a) async {
    (_assetMap[a.companyId] ??= {})[a.id!] = a;
    _write(_assetsOf(a.companyId).doc(a.id).set(a.toMap()));
  }

  @override
  Future<void> deleteAsset(Asset a) async {
    _assetMap[a.companyId]?.remove(a.id);
    _write(_assetsOf(a.companyId).doc(a.id).delete());
  }

  @override
  Future<List<(String, Map<String, Object?>)>> records(String kind) async => [
    for (final m in _recordMap[kind]!.values)
      for (final e in m.entries) (e.key, e.value),
  ];

  @override
  Future<void> saveRecord(String kind, String id, Map<String, Object?> data) async {
    final cid = data['companyId'] as String;
    (_recordMap[kind]![cid] ??= {})[id] = data;
    _write(_companies.doc(cid).collection(kind).doc(id).set(data));
  }

  @override
  Future<void> deleteRecord(String kind, String companyId, String id) async {
    _recordMap[kind]![companyId]?.remove(id);
    _write(_companies.doc(companyId).collection(kind).doc(id).delete());
  }

  @override
  Future<Map<String, String>> settings() async => {..._settings};

  @override
  Future<void> setSetting(String key, String? value) async {
    if (value == null) {
      _settings.remove(key);
    } else {
      _settings[key] = value;
    }
    _write(_users.doc(uid).set({key: value ?? FieldValue.delete()}, SetOptions(merge: true)));
  }

  @override
  Future<Uint8List?> image(Doc d) async {
    if (!d.hasImage) return null;
    try {
      final s = await _docsOf(d.companyId).doc(d.id).collection('files').doc('image').get();
      return (s.data()?['data'] as Blob?)?.bytes;
    } catch (e) {
      _log(e);
      return null;
    }
  }

  /// 7 gün geçerli davet kodu.
  Future<String> createInvite(String companyId, InviteRole role) async {
    final code = inviteCode();
    await _invites.doc(code).set({
      'companyId': companyId,
      'role': role.name,
      'createdBy': uid,
      'expiresAt': Timestamp.fromDate(DateTime.now().add(const Duration(days: 7))),
    });
    return code;
  }

  /// Kodla firmaya katılır. Hata varsa kullanıcıya gösterilecek metni döner.
  Future<String?> join(String raw, {required bool asAdvisor}) async {
    final code = raw.trim().toUpperCase();
    final DocumentSnapshot<Map<String, dynamic>> inv;
    try {
      inv = await _invites.doc(code).get();
    } on FirebaseException {
      return 'Bağlantı yok ya da kod okunamadı.';
    }
    final data = inv.data();
    if (data == null) return 'Bu kod bulunamadı.';
    if ((data['expiresAt'] as Timestamp).toDate().isBefore(DateTime.now())) return 'Kodun süresi dolmuş.';
    final role = data['role'] as String;
    if (asAdvisor != (role == InviteRole.advisor.name)) {
      return asAdvisor ? 'Bu kod mükellef için; müşavir kodu iste.' : 'Bu kod müşavir için; mükellef kodu iste.';
    }
    final ref = _companies.doc(data['companyId'] as String);
    try {
      // Katılma ve kodun silinmesi birlikte: kod ikinci kez kullanılamaz (kurallar da bunu ister).
      await (_db.batch()
            ..update(ref, asAdvisor
                ? {'advisorUid': uid, 'usedInvite': code}
                : {'memberUids': FieldValue.arrayUnion([uid]), 'usedInvite': code})
            ..delete(_invites.doc(code)))
          .commit();
    } on FirebaseException catch (e) {
      return e.code == 'permission-denied' ? 'Bu firmaya katılınamadı (zaten bağlı ya da başka müşaviri var).' : 'Katılınamadı: ${e.code}';
    }
    return null;
  }

  /// Hesap silinirken: üye olunan firmalardan çıkar, kullanıcı ayarlarını siler.
  /// Firmaya gönderilen belgeler firmanın kaydıdır, kalır. Sunucuya ulaşılmadan bitmez (çağıran süre koyar).
  Future<void> leaveAll() async {
    for (final c in _companyMap.values.where((c) => c.memberUids.contains(uid)).toList()) {
      await _companies.doc(c.id).update({'memberUids': FieldValue.arrayRemove([uid])});
    }
    await _users.doc(uid).delete();
  }

  /// Gönderilmemiş yazmalar buluta ulaştı mı (çevrimdışıysa süre dolunca false).
  Future<bool> flush() async {
    try {
      await _db.waitForPendingWrites().timeout(const Duration(seconds: 8));
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Çıkışta bu telefondaki bulut önbelleğini siler; başka hesap eski firmanın verisini göremez.
  /// [close]'dan sonra çağrılır; sonraki erişimde Firestore yeniden kurulur.
  Future<void> wipe() async {
    try {
      await _db.terminate();
      await _db.clearPersistence();
    } catch (e) {
      _log(e);
    }
  }

  @override
  Future<void> clear() async {}

  @override
  Future<void> close() async {
    for (final s in [..._subs, for (final l in _companySubs.values) ...l]) {
      await s.cancel();
    }
    await _changes.close();
  }
}
