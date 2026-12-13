import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../../domain/models/asset.dart';
import '../../domain/models/company.dart';
import '../../domain/ids.dart';
import '../../domain/models/document.dart';
import 'api_client.dart';
import 'image_codec.dart';
import 'local_files.dart';
import 'ledger_store.dart';
import 'sqlite_store.dart';

/// Mizan sunucusundaki firmalar, belgeler ve yan kayıtlar (demirbaş, personel, cari). Cihaz ayarları telefonda kalır.
///
/// Yan kayıtlar telefondaki veritabanında da tutulur (ekranlar oradan okur, ağsız da çalışır). Değişiklik
/// "gönderilecek" diye işaretlenir, hemen ya da sonraki eşitlemede sunucuya gider; eşitleme sunucudaki hâli
/// telefona indirir (gönderilmemiş değişikliğin üstüne yazmaz). Aynı kayda iki cihaz yazarsa son yazan kazanır.
///
/// Fiş görüntüsü küçültülüp EXIF'i atılarak sunucuya yüklenir; telefondaki kopya yalnız sunucu kabul edince
/// silinir. Yükleme olmazsa (çevrimdışı, sürüm çakışması) kopya kalır, sonraki eşitlemede yeniden denenir.
///
/// Çevrimdışı: yeni belge sıraya girer (telefonda, istek kimliğiyle) ve bağlantı gelince gönderilir; istek
/// kimliği sayesinde yanıt kaybolsa da sunucuda çoğalmaz. Son firma ve belge listesi telefonda saklanır,
/// uygulama ağsız açılsa da görünür. Var olan belgenin düzeltilmesi ve durum değişikliği bağlantı ister.
///
/// Belgenin durum değişikliği (gönder, onayla, soru, ret) sunucudaki ayrı uca gider; sunucu durum geçişini
/// ve yetkiyi denetler. Her belgenin sürümü tutulur: başka cihazdaki değişikliğin üstüne yazılmaz.
class ApiStore implements LedgerStore {
  ApiStore(this._api, this._local, this.uid, {Duration poll = const Duration(minutes: 1)}) {
    _first = sync();
    _timer = Timer.periodic(poll, (_) => sync());
  }

  final ApiClient _api;
  final SqliteStore _local;
  final String uid;
  late final Future<void> _first;
  late final Timer _timer;
  final _changes = StreamController<void>.broadcast();

  List<Company> _companies = [];
  final Map<String, String> _roles = {};

  /// Firmaların sunucudaki sürümü: düzenleme ve silmede gönderilir (başkasının değişikliğinin üstüne yazılmaz).
  final Map<String, int> _companyVersions = {};
  final Map<String, (Doc, int)> _docs = {};
  bool ready = false;

  /// Son eşitleme hatası (çevrimdışı vb.); başarılı eşitlemede null.
  String? lastError;

  /// Kayıt anında gönderilirken sunucunun reddettiği yan kaydın iletisi: sonraki eşitlemede de gösterilir.
  String? _recordNote;

  /// Ayarlar yerel kiple karışmasın diye önekli saklanır; çıkışta silinir.
  static const _prefix = 'api.';

  /// Sıradaki (sunucuya gitmemiş) yeni belgeler: istek kimliği → gövde.
  static const _queued = '${_prefix}sira.';

  /// Son sunucu yanıtları (ağsız açılış için).
  static const _cacheMe = '${_prefix}onbellek.ben';
  static const _cacheDocs = '${_prefix}onbellek.belgeler';

  /// Sıradaki belgenin sürümü yerine geçer.
  static const _pending = -1;

  /// Telefondaki sunucu verisinin sahibi: `{"uid": ..., "email": ...}`. Oturum düşüp gönderilmemiş değişiklik
  /// telefonda kaldığında aynı hesap yeniden girince gönderilir; başka hesap girerse önce silinir.
  static const _owner = '${_prefix}sahip';

  /// Gönderilmemiş değişiklik sayısı: sıradaki belgeler, gönderilecek yan kayıtlar ve yüklenmemiş fiş görüntüleri
  /// (sıradaki belgenin görüntüsü belgeyle birlikte sayılır).
  static int pendingIn(Map<String, String> settings) {
    final queued = {
      for (final k in settings.keys)
        if (k.startsWith(_queued)) k.substring(_queued.length),
    };
    var n = queued.length;
    for (final MapEntry(:key, :value) in settings.entries) {
      if (key.startsWith(_dirty) && !value.startsWith('red:')) n++;
      if (key.startsWith('${_prefix}img.') && !queued.contains(key.substring('${_prefix}img.'.length))) n++;
    }
    return n;
  }

  /// Oturumu düşmüş hesabın telefonda kalan gönderilmemiş değişiklikleri: e-postası ve sayısı; yoksa null.
  static ({String email, int count})? leftoverIn(Map<String, String> settings) {
    final count = pendingIn(settings);
    if (count == 0) return null;
    final owner = switch (settings[_owner]) {
      final String raw => jsonDecode(raw),
      null => null,
    };
    return (email: owner is Map && owner['email'] is String ? owner['email'] as String : '', count: count);
  }

  /// Gönderilmemiş değişiklik var mı (çıkışta silinmesin diye).
  Future<bool> get hasPending async => pendingIn(await _local.settings()) > 0;

  /// Telefondaki sunucu verisinin görüntü dosyaları (yerel kipteki temizlik bunları silmesin).
  static Iterable<String> imagesIn(Map<String, String> settings) => [
    for (final MapEntry(:key, :value) in settings.entries)
      if (key.startsWith('${_prefix}img.')) value,
  ];

  /// İlk eşitleme bitince tamamlanır (başarısız olsa da).
  Future<void> get firstSync => _first;

  /// Kullanıcının bu firmadaki rolü: `officeOwner`, `assignedStaff` ya da `member`.
  String? roleOf(String companyId) => _roles[companyId];

  /// Kullanıcı her firmada mükellef (müşavir değil).
  bool get memberOnly => _roles.isNotEmpty && _roles.values.every((r) => r == 'member');

  @override
  Stream<void> get changes => _changes.stream;

  /// Sunucuya henüz gitmemiş belge sayısı.
  int get queuedCount => _docs.values.where((e) => e.$2 == _pending).length;

  /// Belge sırada mı (bağlantı gelince gönderilecek).
  bool isQueued(String id) => _docs[id]?.$2 == _pending;

  /// Belge sunucuda bu kimlikle var (sıradaki ya da gönderilince kimliği değişmiş eski kayıt değil).
  bool isOnServer(String id) => switch (_docs[id]) {
    (_, final v) => v != _pending,
    null => false,
  };

  Future<void>? _running;
  bool _closed = false;

  /// Gönderilen sıradaki belgenin istek kimliği → sunucu kimliği (açık ekran eski kimlikle kaydederse).
  final Map<String, String> _sentAs = {};

  /// Önce sıradaki belgeleri gönderir, sonra firmaları ve belgeleri sunucudan yeniden okur. Aynı anda tek
  /// eşitleme çalışır; ikinci çağrı süreni bekler.
  Future<void> sync() => _running ??= _sync().whenComplete(() => _running = null);

  /// Bu andan sonra başlayan bir eşitleme: süren eşitleme yazmadan önce okumuş olabilir, onu bekleyip yeniden okur.
  Future<void> _syncAfterWrite() async {
    await _running;
    await sync();
  }

  /// Süren eşitleme bitene kadar bekler (sıradaki belgeye dokunmadan önce: gönderimle yarışmasın).
  Future<void> _idle() async {
    for (var running = _running; running != null; running = _running) {
      await running;
    }
  }

  Future<void> _sync() async {
    if (_closed) return;
    await (_adopted ??= _adopt());
    if (_companies.isEmpty) _show(await _local.settings(), cached: true); // ağsız açılış: son bilinen hâl
    try {
      final note = await _flush();
      final me = await _api.call('GET', 'api/ben') as Map<String, dynamic>;
      final rows = <Map<String, dynamic>>[];
      for (final c in (me['companies'] as List).cast<Map<String, dynamic>>()) {
        rows.addAll((await _api.call('GET', 'api/firmalar/${c['id']}/belgeler?adet=500') as List).cast<Map<String, dynamic>>());
      }
      if (_closed) return; // arada çıkış yapıldı: silinen önbellek geri yazılmasın
      // Önbellek sahibiyle saklanır: aynı telefonda giren başka kullanıcı görmez.
      await _local.setSetting(_cacheMe, jsonEncode({'owner': uid, 'me': me}));
      await _local.setSetting(_cacheDocs, jsonEncode({'owner': uid, 'rows': rows}));
      final local = await _local.settings();
      _show(local, cached: true);
      lastError = note ?? _recordNote;
      _recordNote = null;
      for (final key in local.keys.where((k) => k.startsWith('${_prefix}img.')).toList()) {
        await _pushImage(key.substring('${_prefix}img.'.length));
      }
      lastError = await _pushRecords() ?? lastError;
      await _pullRecords();
    } on ApiException catch (e) {
      // Oturum düştüyse ApiClient.onSessionLost uygulamayı yerel kipe döndürür.
      lastError = e.message;
      if (!_closed) _show(await _local.settings(), cached: false);
    } finally {
      ready = true;
      _emit();
    }
  }

  /// Önbellekteki kayıt bu kullanıcınınsa içeriği.
  Object? _cached(Map<String, String> local, String key, String field) => switch (local[key]) {
    final String raw => switch (jsonDecode(raw)) {
      {'owner': final String owner} && final Map<String, dynamic> m when owner == uid => m[field],
      _ => null,
    },
    null => null,
  };

  Future<void>? _adopted;

  /// Telefonda başka hesabın kalan verisi varsa (oturumu düşmüştü) silinir; sahip bu hesap olur.
  /// Sahibi belli olmayan bekleyen değişiklik de yabancı sayılır, gönderilmeden silinir.
  Future<void> _adopt() async {
    final local = await _local.settings();
    final owner = switch (local[_owner]) {
      final String raw => (jsonDecode(raw) as Map)['uid'],
      null => null,
    };
    if (owner != uid && (owner != null || pendingIn(local) > 0)) await wipeLocal(_local);
    await _local.setSetting(_owner, jsonEncode({'uid': uid, 'email': _api.session?.email ?? ''}));
  }

  /// Bellekteki listeyi kurar: [cached] ise sunucunun son yanıtından, değilse eldekinden; sıradakiler eklenir.
  void _show(Map<String, String> local, {required bool cached}) {
    if (cached) {
      if (_cached(local, _cacheMe, 'me') case final Map<String, dynamic> me) {
        final companies = (me['companies'] as List).cast<Map<String, dynamic>>();
        _companies = [for (final c in companies) companyFromJson(c, uid)];
        _roles
          ..clear()
          ..addAll({for (final c in companies) c['id'] as String: c['role'] as String});
        _companyVersions
          ..clear()
          ..addAll({for (final c in companies) c['id'] as String: (c['version'] as num?)?.toInt() ?? 0});
      }
      _docs.clear();
      if (_cached(local, _cacheDocs, 'rows') case final List rows) {
        for (final r in rows.cast<Map<String, dynamic>>()) {
          final d = _withImage(docFromJson(r), local);
          _docs[d.id!] = (d, (r['version'] as num).toInt());
        }
      }
    }
    _docs.removeWhere((_, e) => e.$2 == _pending);
    for (final e in local.entries.where((e) => e.key.startsWith(_queued))) {
      final d = _withImage(_queuedDoc(e.key.substring(_queued.length), jsonDecode(e.value) as Map<String, dynamic>), local);
      _docs[d.id!] = (d, _pending);
    }
  }

  /// Sıradaki belgeleri gönderir. Ağ yoksa ya da oturum düştüyse durur (hata yukarı gider). Sunucu reddederse
  /// belge sırada kalır (kullanıcı düzeltir ya da siler); firma artık görülemiyorsa (404) sıradan ve telefondan
  /// silinir, kullanıcıya söylenir. Kullanıcıya gösterilecek metni döndürür.
  Future<String?> _flush() async {
    String? note;
    final queued = await _local.settings();
    for (final key in queued.keys.where((k) => k.startsWith(_queued)).toList()) {
      final requestId = key.substring(_queued.length);
      final q = jsonDecode(queued[key]!) as Map<String, dynamic>;
      final String id;
      try {
        final created = await _api.call(
          'POST',
          'api/firmalar/${q['companyId']}/belgeler',
          body: {'requestId': requestId, 'document': q['document'], 'source': q['source'], 'submit': q['status'] == DocStatus.sent.name},
        ) as Map<String, dynamic>;
        id = created['id'] as String;
        _sentAs[requestId] = id;
        await _settle(id, requestId, q);
      } on ApiException catch (x) {
        if (x.status == null || x.status == 401) rethrow;
        if (x.status == 404) {
          note = 'Erişimin kaldırılan bir firmaya eklenen belge gönderilemedi; telefondan silindi.';
          final image = (await _local.settings())['${_prefix}img.$requestId'];
          await _setImage(requestId, null);
          if (image != null) await deleteFile(image);
          await _local.setSetting(key, null);
        } else {
          note = 'Sıradaki belge gönderilemedi: ${x.message}';
        }
        continue;
      }
      // Görüntü yolu sunucu kimliğine taşınır, sonra sıradan çıkar (arada kapanırsa yeniden gönderim çoğalmaz).
      if ((await _local.settings())['${_prefix}img.$requestId'] case final String path) {
        await _setImage(id, path);
        await _setImage(requestId, null);
      }
      await _local.setSetting(key, null);
    }
    return note;
  }

  /// Aynı istek kimliğiyle önceden oluşmuş belge (yanıtı kaybolan istek) sıradaki son hâle getirilir:
  /// taslaksa düzeltme yazılır, sıradaki "gönderildi" ise gönderilir. Gönderilmiş belgeye dokunulmaz.
  Future<void> _settle(String id, String requestId, Map<String, dynamic> q) async {
    final r = await _api.call('GET', 'api/belgeler/$id') as Map<String, dynamic>;
    final server = docFromJson(r);
    if (server.status != DocStatus.draft) return;
    var version = (r['version'] as num).toInt();
    final want = _queuedDoc(id, q);
    if (jsonEncode(fieldsJson(server)) != jsonEncode(fieldsJson(want))) {
      version = await _version('PUT', 'api/belgeler/$id', {'document': fieldsJson(want), 'version': version});
    }
    if (want.status == DocStatus.sent) await _version('POST', 'api/belgeler/$id/gonder', {'version': version});
  }

  Doc _queuedDoc(String requestId, Map<String, dynamic> q) => docFromJson({
    ...(q['document'] as Map<String, dynamic>),
    'id': requestId,
    'companyId': q['companyId'],
    'status': q['status'],
    'source': q['source'],
    'createdAt': q['createdAt'],
  });

  /// Çıkış ya da oturum düşmesiyle kapanan depo telefona yazmaz: süren bir kayıt silinen verinin yerine
  /// sahipsiz bekleyen bırakmasın (başka hesap girince onun adına gönderilirdi).
  void _open() {
    if (_closed) throw const SessionLost();
  }

  /// Yeni belgeyi (ya da sıradakinin düzeltilmiş hâlini) sıraya koyar.
  Future<void> _enqueue(String requestId, Doc d) async {
    _open();
    await _local.setSetting(
      '$_queued$requestId',
      jsonEncode({
        'companyId': d.companyId,
        'document': fieldsJson(d),
        'source': d.source.name,
        'status': d.status.name,
        'createdAt': d.createdAt.toUtc().toIso8601String(),
      }),
    );
    await _setImage(requestId, d.imagePath);
    _docs[requestId] = (
      _withImage(
        _queuedDoc(requestId, jsonDecode((await _local.settings())['$_queued$requestId']!) as Map<String, dynamic>),
        await _local.settings(),
      ),
      _pending,
    );
    _emit();
  }

  /// Çıkıştan önce: sıradakileri göndermeyi dener; sırada belge kaldıysa false.
  Future<bool> flush() async {
    await sync();
    return queuedCount == 0;
  }

  void _emit() {
    if (!_changes.isClosed) _changes.add(null);
  }

  @override
  Future<List<Company>> companies() async => _companies;

  @override
  Future<void> saveCompany(Company c) => putCompany(c);

  /// Firmayı sunucuda ekler (bilinmeyen kimlik) ya da günceller; sunucunun verdiği kimlik döner.
  /// Ekleme yalnız büro sahibine, düzenleme sahibe ve atanmış çalışana açık (sunucu denetler).
  Future<String> putCompany(Company c) async {
    final body = {
      'name': c.name,
      'taxId': c.taxId,
      'bookType': c.bookType.name,
      'hasCar': c.hasCar,
      'address': c.address,
      'taxOffice': c.taxOffice,
    };
    final known = c.id != null && _companies.any((x) => x.id == c.id);
    final String id;
    if (known) {
      await _api.call('PUT', 'api/firmalar/${c.id}', body: {...body, 'version': _companyVersions[c.id] ?? 0});
      id = c.id!;
    } else {
      final r = await _api.call('POST', 'api/firmalar', body: body) as Map<String, dynamic>;
      id = r['id'] as String;
    }
    await _syncAfterWrite();
    return id;
  }

  /// Yalnız büro sahibi, yalnız belgesi ve yan kaydı olmayan firmayı siler (sunucu denetler, iletisi gösterilir).
  @override
  Future<void> deleteCompany(String id) async {
    await _api.call('DELETE', 'api/firmalar/$id?surum=${_companyVersions[id] ?? 0}');
    await _syncAfterWrite();
  }

  /// Sahibi olunan bürolar ve çalışanları (sahip değilse boş).
  Future<List<OfficeTeam>> teams() async => [
    for (final o in (await _api.call('GET', 'api/burolar') as List).cast<Map<String, dynamic>>())
      OfficeTeam(
        id: o['id'] as String,
        name: o['name'] as String,
        activeInvites: (o['activeInvites'] as num).toInt(),
        staff: [
          for (final s in (o['staff'] as List).cast<Map<String, dynamic>>())
            StaffMember(
              id: s['id'] as String,
              name: s['displayName'] as String,
              email: s['email'] as String,
              companies: (s['companies'] as num).toInt(),
            ),
        ],
      ),
  ];

  /// Büro sahibi: çalışan davet kodu üretir (çalışan kodla kayıt olur ya da katılır).
  Future<String> createStaffInvite(String officeId) async {
    final r = await _api.call('POST', 'api/burolar/$officeId/davet', body: const <String, Object>{}) as Map<String, dynamic>;
    return r['code'] as String;
  }

  /// Çalışanı bürodan çıkarır; firma atamaları da kalkar.
  Future<void> removeStaff(String officeId, String staffId) => _api.call('DELETE', 'api/burolar/$officeId/calisanlar/$staffId');

  /// Firmanın bürosundaki çalışanlar ve firmaya atanıp atanmadıkları.
  Future<List<StaffMember>> companyStaff(String companyId) async => [
    for (final s in (await _api.call('GET', 'api/firmalar/$companyId/calisanlar') as List).cast<Map<String, dynamic>>())
      StaffMember(id: s['id'] as String, name: s['displayName'] as String, email: s['email'] as String, assigned: s['assigned'] as bool),
  ];

  Future<void> setAssignment(String companyId, String staffId, {required bool assigned}) =>
      _api.call('PUT', 'api/firmalar/$companyId/calisanlar/$staffId', body: {'assigned': assigned});

  /// Müşavirin istediği eksik belgeler (sunucu sıralar: önce açık, sonra yanıtlanmış; son gün ve eklenme sırasıyla).
  Future<List<DocRequest>> requests({String? companyId}) async => [
    for (final r in (await _api.call('GET', 'api/istekler${companyId == null ? '' : '?firma=${Uri.encodeQueryComponent(companyId)}'}') as List)
        .cast<Map<String, dynamic>>())
      DocRequest.fromJson(r),
  ];

  /// Açık isteği bu firmadaki bir belgeyle ve/veya notla yanıtlar; sunucudaki yeni hâli döner.
  Future<DocRequest> answerRequest(DocRequest r, {String? documentId, String? reply}) async => DocRequest.fromJson(
    await _api.call('POST', 'api/istekler/${r.id}/yanit', body: {'documentId': documentId, 'reply': reply, 'version': r.version})
        as Map<String, dynamic>,
  );

  @override
  Future<List<Doc>> docs() async => [for (final (d, _) in _docs.values) d];

  @override
  Future<String> saveDoc(Doc d) async {
    await _idle();
    var id = _sentAs[d.id] ?? d.id!;
    final known = _docs[id];
    if (known == null || known.$2 == _pending) {
      if (d.status != DocStatus.draft && d.status != DocStatus.sent) {
        throw const ApiException('Yeni belge yalnız taslak ya da gönderilmiş olabilir.');
      }
      if (known != null) {
        await _enqueue(id, d); // sıradaki belge düzeltildi: sıradaki gövde güncellenir
        return id;
      }
      // Telefonun verdiği kimlik istek kimliği olur (yanıt kaybolursa aynı istek çoğalmaz); belge kimliğini sunucu verir.
      try {
        final created = await _api.call(
          'POST',
          'api/firmalar/${d.companyId}/belgeler',
          body: {'requestId': id, 'document': fieldsJson(d), 'source': d.source.name, 'submit': d.status == DocStatus.sent},
        ) as Map<String, dynamic>;
        id = created['id'] as String;
      } on ApiException catch (e) {
        if (e.status != null) rethrow; // sunucu reddetti: kullanıcı düzeltsin
        await _enqueue(id, d); // ağ yok ya da yanıt gelmedi: sırada bekler
        lastError = 'Bağlantı yok. Belge sırada, bağlantı gelince gönderilir.';
        return id;
      }
    } else {
      final (prev, version0) = known;
      var version = version0;
      if (jsonEncode(fieldsJson(prev)) != jsonEncode(fieldsJson(d))) {
        version = await _version('PUT', 'api/belgeler/$id', {'document': fieldsJson(d), 'version': version});
      }
      if (d.status != prev.status) {
        final body = {'version': version, if (d.note != null) 'note': d.note};
        await _version('POST', switch (d.status) {
          DocStatus.sent => 'api/belgeler/$id/gonder',
          DocStatus.approved => 'api/belgeler/$id/onay',
          DocStatus.question => 'api/belgeler/$id/soru',
          DocStatus.rejected => 'api/belgeler/$id/ret',
          _ => throw ApiException('Belge "${d.status.label}" durumuna getirilemez.'),
        }, body);
      }
    }
    await _setImage(id, d.imagePath);
    await _reload(id);
    try {
      await _pushImage(id);
    } on ApiException catch (e) {
      lastError = e.message; // belge kaydedildi; görüntü sonraki eşitlemede yeniden denenir
    }
    return id;
  }

  Future<int> _version(String method, String path, Object body) async {
    final r = await _api.call(method, path, body: body) as Map<String, dynamic>;
    return (r['version'] as num).toInt();
  }

  /// Sunucunun kaydettiği hâli (düzeltilmiş tutarlar, yeni sürüm).
  Future<void> _reload(String id) async {
    final r = await _api.call('GET', 'api/belgeler/$id') as Map<String, dynamic>;
    _docs[id] = (_withImage(docFromJson(r), await _local.settings()), (r['version'] as num).toInt());
  }

  @override
  Future<void> deleteDoc(Doc d) async {
    await _idle(); // sıradaki belge gönderilirken silinirse sunucudaki hâli silinir
    final id = _sentAs[d.id] ?? d.id!;
    final known = _docs[id];
    if (known?.$2 == _pending) {
      await _local.setSetting('$_queued$id', null);
    } else if (known != null) {
      await _api.call('DELETE', 'api/belgeler/$id?surum=${known.$2}');
    }
    _docs.remove(id);
    final pending = (await _local.settings())['${_prefix}img.$id'];
    await _setImage(id, null);
    if (pending != null) await deleteFile(pending);
  }

  /// Müşavir: mükellef davet kodu üretir (10 karakter, 7 gün, tek kullanımlık).
  Future<String> createInvite(String companyId) async {
    final r = await _api.call('POST', 'api/firmalar/$companyId/davet', body: const <String, Object>{}) as Map<String, dynamic>;
    return r['code'] as String;
  }

  /// Var olan hesapla katılır: mükellef kodu firmaya, çalışan kodu müşavir bürosuna.
  /// [office] true ise [id] büronun kimliğidir (firma görmek için büro sahibinin ataması gerekir).
  Future<({String id, bool office})> join(String code) async {
    final r = await _api.call('POST', 'api/davetler/katil', body: {'code': code.trim()}) as Map<String, dynamic>;
    await _syncAfterWrite();
    return (id: r['companyId'] as String, office: r['kind'] == 'office');
  }

  // Sunucuya henüz yüklenmemiş görüntünün telefondaki yolu, belge kimliğine göre yerel ayarlarda tutulur.
  Doc _withImage(Doc d, Map<String, String> local) => switch (local['${_prefix}img.${d.id}']) {
    final path? => d.copyWith(imagePath: () => path),
    null => d,
  };

  Future<void> _setImage(String id, String? path) async {
    _open();
    await _local.setSetting('${_prefix}img.$id', path);
  }

  /// Bekleyen görüntüyü yükler. Onaylanmış belgenin görüntüsü değişmez: kopya telefonda kalır.
  Future<void> _pushImage(String id) async {
    final key = '${_prefix}img.$id';
    final path = (await _local.settings())[key];
    final known = _docs[id];
    if (path == null || known == null || known.$2 == _pending || known.$1.status.booked) return;
    if (!fileExists(path)) return _local.setSetting(key, null);
    final jpeg = await compressForCloud(path);
    if (jpeg == null) return; // okunamayan dosya: kullanıcının kopyası silinmez
    final r = await _api.upload('PUT', 'api/belgeler/$id/gorsel?surum=${known.$2}', jpeg) as Map<String, dynamic>;
    // Yükleme sürerken yeni görüntü seçildiyse yenisi bekler, eskisi silinir.
    if ((await _local.settings())[key] == path) await _local.setSetting(key, null);
    await deleteFile(path);
    final now = _docs[id];
    if (now != null) _docs[id] = (now.$1.copyWith(imagePath: () => null, hasImage: true), (r['version'] as num).toInt());
    _emit();
  }

  // --- Yan kayıtlar: demirbaş, personel, cari ---

  /// Telefondaki tür adı → sunucudaki.
  static const _recordPaths = {'assets': 'demirbas', 'employees': 'personel', 'moves': 'cari'};

  /// Gönderilecek kayıt: `api.kayit.TÜR.KİMLİK` = `kaydet:FİRMA`, `sil:FİRMA` ya da sunucunun reddettiği
  /// `red:FİRMA` (bir daha gönderilmez, telefondaki kayıt silinmez; kullanıcı düzeltip kaydedince yeniden gider).
  static const _dirty = '${_prefix}kayit.';

  /// Sunucu kaydından önce girilmiş kayıtların taşınması cihazda bir kez yapılır (çıkışta silinmez: başka
  /// hesap eski kopyaları sunucuya geri yazmasın).
  static const _recordsMigrated = 'api-kayit-tasindi';

  /// Bu hesapta görülen sunucu firmaları: erişim kalkınca ya da çıkışta telefondaki kayıtları silinir.
  static const _seenCompanies = '${_prefix}firmalar';
  static final _guid = RegExp(r'^[0-9a-fA-F]{8}-([0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$');

  @override
  Future<List<Asset>> assets() => _local.assets();
  @override
  Future<void> saveAsset(Asset a) => _saveRecord('assets', a.id!, a.toMap());
  @override
  Future<void> deleteAsset(Asset a) => _deleteRecord('assets', a.companyId, a.id!);
  @override
  Future<List<(String, Map<String, Object?>)>> records(String kind) => _local.records(kind);
  @override
  Future<void> saveRecord(String kind, String id, Map<String, Object?> data) => _saveRecord(kind, id, data);
  @override
  Future<void> deleteRecord(String kind, String companyId, String id) => _deleteRecord(kind, companyId, id);

  /// Firmanın telefondaki yan kayıtlarını ve gönderilecek işaretlerini siler (personel TCKN'si, maaş vb.).
  Future<void> _forgetCompany(String companyId) => _forget(_local, companyId);

  static Future<void> _forget(SqliteStore local, String companyId) async {
    for (final kind in _recordPaths.keys) {
      for (final (id, data) in await _recordsOf(local, kind)) {
        if (data['companyId'] == companyId) {
          await _deleteIn(local, kind, companyId, id);
          await local.setSetting('$_dirty$kind.$id', null);
        }
      }
    }
    await local.deleteCompany(companyId);
  }

  Future<List<(String, Map<String, Object?>)>> _localRecords(String kind) => _recordsOf(_local, kind);

  static Future<List<(String, Map<String, Object?>)>> _recordsOf(SqliteStore local, String kind) async =>
      kind == 'assets' ? [for (final a in await local.assets()) (a.id!, a.toMap())] : await local.records(kind);

  Future<void> _localSave(String kind, String id, Map<String, Object?> data) =>
      kind == 'assets' ? _local.saveAsset(Asset.fromMap(id, data)) : _local.saveRecord(kind, id, data);

  Future<void> _localDelete(String kind, String companyId, String id) => _deleteIn(_local, kind, companyId, id);

  static Future<void> _deleteIn(SqliteStore local, String kind, String companyId, String id) async {
    if (kind != 'assets') return local.deleteRecord(kind, companyId, id);
    for (final a in await local.assets()) {
      if (a.id == id) await local.deleteAsset(a);
    }
  }

  Future<void> _saveRecord(String kind, String id, Map<String, Object?> data) async {
    _open();
    await _localSave(kind, id, data);
    _open();
    await _local.setSetting('$_dirty$kind.$id', 'kaydet:${data['companyId']}');
    _noteRecord(await _pushRecord('$_dirty$kind.$id'));
  }

  Future<void> _deleteRecord(String kind, String companyId, String id) async {
    _open();
    await _localDelete(kind, companyId, id);
    _open();
    await _local.setSetting('$_dirty$kind.$id', 'sil:$companyId');
    _noteRecord(await _pushRecord('$_dirty$kind.$id'));
  }

  void _noteRecord(String? note) {
    if (note == null) return;
    lastError = _recordNote = note;
    _emit();
  }

  /// Sunucudaki hâli telefona geri yazar (yoksa telefondan siler); ağ hatasında sonraki indirme düzeltir.
  Future<void> _restoreRecord(String kind, String companyId, String id) async {
    try {
      final rows = (await _api.call('GET', 'api/firmalar/$companyId/kayitlar/${_recordPaths[kind]}') as List).cast<Map<String, dynamic>>();
      // Arada kapandıysa ya da kullanıcı kaydı yeniden değiştirdiyse (yeni işaret) dokunulmaz: yeni hâl gönderilecek.
      if (_closed || (await _local.settings())['$_dirty$kind.$id'] != null) return;
      final row = rows.where((r) => r['id'] == id).firstOrNull;
      if (row == null) {
        await _localDelete(kind, companyId, id);
      } else {
        await _localSave(kind, id, {...row['data'] as Map<String, dynamic>, 'companyId': companyId});
      }
    } on ApiException {
      // sonraki eşitlemede indirilir
    }
  }

  /// Tek kaydı gönderir; ağ yoksa işaret kalır (sonraki eşitleme). Sunucu reddederse (geçersiz içerik, firma
  /// görülemiyor) işaret kalkar, telefondaki kayıt kalır; dönem kilitliyse (409) işaret kalkar ve sonraki indirme
  /// sunucudaki hâli geri getirir. Kullanıcıya gösterilecek metni döndürür.
  Future<String?> _pushRecord(String key) async {
    final mark = (await _local.settings())[key];
    if (mark == null) return null;
    final rest = key.substring(_dirty.length);
    final dot = rest.indexOf('.');
    final kind = rest.substring(0, dot), id = rest.substring(dot + 1);
    final (op, companyId) = (mark.substring(0, mark.indexOf(':')), mark.substring(mark.indexOf(':') + 1));
    final url = 'api/firmalar/$companyId/kayitlar/${_recordPaths[kind]}/$id';
    if (op == 'red') return null;
    String? next; // işaretin yeni değeri: null = gönderildi
    String? note;
    var restore = false;
    try {
      if (op == 'sil') {
        await _api.call('DELETE', url);
      } else {
        final data = (await _localRecords(kind)).where((r) => r.$1 == id).firstOrNull?.$2;
        if (data != null) await _api.call('PUT', url, body: {'data': data});
      }
    } on ApiException catch (e) {
      final status = e.status;
      // Ağ yok, oturum düştü, sunucu geçici hata ya da hız sınırı: işaret kalır, sonra yeniden denenir.
      if (status == null || status == 401 || status == 429 || status >= 500) return null;
      if (status == 409) {
        // Dönem kilitli: değişiklik bırakılır, işaret kalkar; ardından gelen indirme sunucudaki hâli geri yazar.
        note = 'Değişiklik geri alındı: ${e.message}';
        restore = true;
      } else if (!(op == 'sil' && status == 404)) {
        next = 'red:$companyId'; // geçersiz içerik ya da firma görülemiyor: telefondaki kayıt korunur
        note = 'Kayıt sunucuya gönderilemedi: ${e.message}';
      }
    }
    // Gönderim sürerken aynı kayıt yeniden değiştiyse işaret kalır, sonra yeniden gider.
    if ((await _local.settings())[key] == mark) {
      await _local.setSetting(key, next);
      if (restore) await _restoreRecord(kind, companyId, id);
    }
    return note;
  }

  Future<String?> _pushRecords() async {
    final local = await _local.settings();
    if (local[_recordsMigrated] == null) {
      // Sunucu kaydından önce telefonda girilmiş kayıtlar bir kez gönderilir (silinmesin).
      // Sunucu GUID kimlik ister: eski 20 karakterlik kimlikli kayıt yeni kimlikle yeniden yazılır.
      final mine = {for (final c in _companies) c.id};
      for (final kind in _recordPaths.keys) {
        for (final (old, data) in await _localRecords(kind)) {
          if (!mine.contains(data['companyId'])) continue;
          var id = old;
          if (!_guid.hasMatch(old)) {
            id = uuid4();
            await _localSave(kind, id, data);
            await _localDelete(kind, data['companyId']! as String, old);
          }
          await _local.setSetting('$_dirty$kind.$id', 'kaydet:${data['companyId']}');
        }
      }
      await _local.setSetting(_recordsMigrated, '1');
    }
    String? note;
    for (final key in (await _local.settings()).keys.where((k) => k.startsWith(_dirty)).toList()) {
      note = await _pushRecord(key) ?? note;
    }
    return note;
  }

  /// Sunucudaki hâli telefona indirir; gönderilmeyi bekleyen ya da reddedilen kayda dokunmaz. Erişimi
  /// kalkan firmanın telefondaki kayıtlarını siler.
  Future<void> _pullRecords() async {
    final current = {for (final c in _companies) c.id!};
    final seen = {...?(await _local.settings())[_seenCompanies]?.split(',').where((s) => s.isNotEmpty)};
    for (final gone in seen.difference(current)) {
      await _forgetCompany(gone);
    }
    await _local.setSetting(_seenCompanies, current.join(','));
    for (final company in _companies) {
      for (final MapEntry(key: kind, value: path) in _recordPaths.entries) {
        final rows = (await _api.call('GET', 'api/firmalar/${company.id}/kayitlar/$path') as List).cast<Map<String, dynamic>>();
        if (_closed) return;
        final dirty = {
          for (final k in (await _local.settings()).keys.where((k) => k.startsWith('$_dirty$kind.'))) k.substring('$_dirty$kind.'.length),
        };
        final server = {for (final r in rows) r['id'] as String: r['data'] as Map<String, dynamic>};
        for (final (id, data) in await _localRecords(kind)) {
          if (data['companyId'] == company.id && !server.containsKey(id) && !dirty.contains(id)) {
            await _localDelete(kind, company.id!, id);
          }
        }
        for (final MapEntry(key: id, value: data) in server.entries) {
          if (!dirty.contains(id)) await _localSave(kind, id, {...data, 'companyId': company.id});
        }
      }
    }
  }

  @override
  Future<Map<String, String>> settings() async => {
    for (final e in (await _local.settings()).entries)
      if (e.key.startsWith(_prefix)) e.key.substring(_prefix.length): e.value,
  };

  @override
  Future<void> setSetting(String key, String? value) => _local.setSetting('$_prefix$key', value);

  @override
  Future<Uint8List?> image(Doc d) async {
    if (!d.hasImage) return null;
    try {
      return await _api.download('api/belgeler/${d.id}/gorsel');
    } on ApiException {
      return null;
    }
  }

  /// Çıkışta: bu hesabın telefonda kalan her şeyini siler (ayarlar, fiş görüntüleri, sunucu firmalarına girilmiş
  /// personel/demirbaş/cari). Aynı telefonda giren başka kullanıcı görmez; yerel kipin verisine dokunmaz.
  Future<void> wipe() async {
    _closed = true;
    _timer.cancel();
    await _idle(); // süren eşitleme silinenleri geri yazmasın
    await wipeLocal(_local, companies: [for (final c in _companies) c.id!]);
  }

  /// Oturum düştüğünde, gönderilmemiş değişiklik varken: yalnız gönderilecekler (sıradaki belgeler, görüntüleri,
  /// işaretli yan kayıtlar) ve bunları sonra silebilmek için firma kimlikleri kalır. Sunucudan inen önbellek ve
  /// öteki yan kayıtlar (personel TCKN'si, maaş) silinir: uzaktan oturum kapatmak telefondaki veriyi de kaldırsın.
  Future<void> release() async {
    _closed = true;
    _timer.cancel();
    await _idle();
    final settings = await _local.settings();
    final ids = _companiesIn(settings, [for (final c in _companies) c.id!]);
    await _local.setSetting(_seenCompanies, ids.join(','));
    for (final key in settings.keys.where((k) => k.startsWith('${_prefix}onbellek.'))) {
      await _local.setSetting(key, null);
    }
    for (final kind in _recordPaths.keys) {
      for (final (id, data) in await _localRecords(kind)) {
        final mark = settings['$_dirty$kind.$id'];
        if (!ids.contains(data['companyId']) || (mark != null && !mark.startsWith('red:'))) continue;
        await _localDelete(kind, data['companyId']! as String, id);
        await _local.setSetting('$_dirty$kind.$id', null);
      }
    }
  }

  /// Telefonda verisi olabilecek sunucu firmaları: görülenler, önbellekteki son liste ve [extra].
  static Set<String> _companiesIn(Map<String, String> settings, Iterable<String> extra) {
    final cachedMe = switch (settings[_cacheMe]) {
      final String raw => (jsonDecode(raw) as Map)['me'],
      null => null,
    };
    return {
      ...?settings[_seenCompanies]?.split(','),
      if (cachedMe is Map)
        for (final c in (cachedMe['companies'] as List).cast<Map<String, dynamic>>()) c['id'] as String,
      ...extra,
    }..remove('');
  }

  /// [wipe]'ın ApiStore açık değilken çalışanı (oturumu düşmüş hesabın kalan verisi). Sahip işareti en son
  /// silinir: arada kesilirse kalan veri yine bu hesabın bilinir, sonraki girişte yeniden silinir.
  static Future<void> wipeLocal(SqliteStore local, {Iterable<String> companies = const []}) async {
    final settings = await local.settings();
    final ids = _companiesIn(settings, companies);
    for (final id in ids) {
      await _forget(local, id);
    }
    for (final e in settings.entries.where((e) => e.key.startsWith(_prefix) && e.key != _owner).toList()) {
      if (e.key.startsWith('${_prefix}img.')) await deleteFile(e.value);
      await local.setSetting(e.key, null);
    }
    await local.setSetting(_owner, null);
  }

  @override
  Future<void> clear() => wipe();

  @override
  Future<void> close() async {
    _closed = true;
    _timer.cancel();
    await _changes.close();
  }
}

// --- Sunucu sözleşmesi (Mizan.Api/Endpoints/Contracts.cs) ---

/// Sunucuya giden düzenlenebilir alanlar (DocumentFields).
Map<String, Object?> fieldsJson(Doc d) => {
  'direction': d.direction.name,
  'type': d.type.name,
  'partyName': d.partyName,
  'partyTaxId': d.partyTaxId,
  'buyerTaxId': d.buyerTaxId,
  'number': d.number,
  'zNo': d.zNo,
  'ettn': d.ettn,
  'date': d.date == null ? null : _day(d.date!),
  'lines': [
    for (final l in d.lines) {'rate': l.rate, 'base': l.base, 'vat': l.vat},
  ],
  'total': d.total,
  'payment': d.payment.name,
  'category': d.category.name,
  'uncertain': d.uncertain.toList()..sort(),
  'items': [
    for (final i in d.items) {'name': i.name, 'qty': i.qty, 'unit': i.unit, 'price': i.price, 'rate': i.rate},
  ],
  'partyAddress': d.partyAddress.isEmpty ? null : d.partyAddress,
  'partyTaxOffice': d.partyTaxOffice.isEmpty ? null : d.partyTaxOffice,
};

String _day(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

T _pick<T extends Enum>(List<T> values, Object? name) =>
    values.where((v) => v.name == name).firstOrNull ?? (throw FormatException('Bilinmeyen değer: $name'));

double _num(Object? v) => (v as num).toDouble();

/// Sunucudaki belge (DocumentDto).
Doc docFromJson(Map<String, dynamic> m) => Doc(
  id: m['id'] as String,
  companyId: m['companyId'] as String,
  direction: _pick(Direction.values, m['direction']),
  type: _pick(DocType.values, m['type']),
  status: _pick(DocStatus.values, m['status']),
  source: _pick(DocSource.values, m['source']),
  partyName: m['partyName'] as String?,
  partyTaxId: m['partyTaxId'] as String?,
  buyerTaxId: m['buyerTaxId'] as String?,
  number: m['number'] as String?,
  zNo: m['zNo'] as String?,
  ettn: m['ettn'] as String?,
  date: switch (m['date']) {
    final String s => DateTime.parse(s),
    _ => null,
  },
  lines: [
    for (final l in (m['lines'] as List? ?? const []).cast<Map<String, dynamic>>())
      VatLine(rate: (l['rate'] as num).toInt(), base: _num(l['base']), vat: _num(l['vat'])),
  ],
  total: (m['total'] as num?)?.toDouble(),
  payment: _pick(Payment.values, m['payment']),
  category: _pick(Category.values, m['category']),
  note: m['note'] as String?,
  uncertain: {...(m['uncertain'] as List? ?? const []).cast<String>()},
  items: [
    for (final i in (m['items'] as List? ?? const []).cast<Map<String, dynamic>>())
      InvoiceItem(
        name: i['name'] as String,
        qty: _num(i['qty']),
        unit: i['unit'] as String? ?? 'Adet',
        price: _num(i['price']),
        rate: (i['rate'] as num).toInt(),
      ),
  ],
  partyAddress: m['partyAddress'] as String? ?? '',
  partyTaxOffice: m['partyTaxOffice'] as String? ?? '',
  hasImage: m['hasImage'] == true,
  createdAt: DateTime.parse(m['createdAt'] as String).toLocal(),
);

/// Sunucudaki firma (CompanyDto). Firmanın sorumlusu büro olduğundan mobilde kimse "sorumlu" değildir
/// (silme ve ayrılma müşavir panelinden).
Company companyFromJson(Map<String, dynamic> m, String uid) => Company(
  id: m['id'] as String,
  name: m['name'] as String,
  taxId: m['taxId'] as String,
  bookType: _pick(BookType.values, m['bookType']),
  hasCar: m['hasCar'] == true,
  address: m['address'] as String? ?? '',
  taxOffice: m['taxOffice'] as String? ?? '',
  advisorUid: 'buro',
  memberUids: m['role'] == 'member' ? [uid] : const [],
);

/// Büro sahibinin bürosu.
class OfficeTeam {
  const OfficeTeam({required this.id, required this.name, required this.staff, required this.activeInvites});
  final String id;
  final String name;
  final List<StaffMember> staff;

  /// Kullanılmamış, süresi dolmamış çalışan davet kodu sayısı.
  final int activeInvites;
}

/// Büro çalışanı. [companies] büroda atandığı firma sayısı, [assigned] bakılan firmaya atanmış mı.
class StaffMember {
  const StaffMember({required this.id, required this.name, required this.email, this.companies = 0, this.assigned = false});
  final String id;
  final String name;
  final String email;
  final int companies;
  final bool assigned;
}

/// Belge isteğinin durumu: mükellef yanıtlar, müşavir kapatır (web'de).
enum RequestState { open, answered, closed }

/// Müşavirin istediği eksik belge ("Kasım akaryakıt faturası").
class DocRequest {
  const DocRequest({
    required this.id,
    required this.companyId,
    required this.companyName,
    required this.title,
    required this.state,
    required this.version,
    this.note,
    this.due,
    this.cancelled = false,
    this.documentId,
    this.reply,
  });

  factory DocRequest.fromJson(Map<String, dynamic> m) => DocRequest(
    id: m['id'] as String,
    companyId: m['companyId'] as String,
    companyName: m['companyName'] as String? ?? '',
    title: m['title'] as String,
    note: m['note'] as String?,
    due: switch (m['due']) {
      final String d => DateTime.tryParse(d),
      _ => null,
    },
    // Bilinmeyen durum (yeni sunucu sürümü) yanıtlanamaz sayılır.
    state: RequestState.values.where((s) => s.name == m['status']).firstOrNull ?? RequestState.closed,
    cancelled: m['cancelled'] == true,
    documentId: m['documentId'] as String?,
    reply: m['reply'] as String?,
    version: (m['version'] as num).toInt(),
  );

  final String id;
  final String companyId;
  final String companyName;
  final String title;
  final String? note;

  /// İsteğe bağlı son gün (yalnız tarih).
  final DateTime? due;
  final RequestState state;

  /// Yanıt gelmeden kapatıldı.
  final bool cancelled;
  final String? documentId;
  final String? reply;

  /// Yanıtta gönderilir: arada müşavir değiştirdiyse sunucu reddeder.
  final int version;

  bool get open => state == RequestState.open;
}
