import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../../domain/models/asset.dart';
import '../../domain/models/company.dart';
import '../../domain/models/document.dart';
import 'api_client.dart';
import 'image_codec.dart';
import 'local_files.dart';
import 'ledger_store.dart';
import 'sqlite_store.dart';

/// Mizan sunucusundaki firmalar ve belgeler. Firmalar ve belgeler sunucudan gelir; sunucuda karşılığı
/// henüz olmayan kayıtlar (demirbaş, personel, cari) ve cihaz ayarları bu telefonda kalır.
///
/// Fiş görüntüsü küçültülüp EXIF'i atılarak sunucuya yüklenir; telefondaki kopya yalnız sunucu kabul edince
/// silinir. Yükleme olmazsa (çevrimdışı, sürüm çakışması) kopya kalır, sonraki eşitlemede yeniden denenir.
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
  final Map<String, (Doc, int)> _docs = {};
  bool ready = false;

  /// Son eşitleme hatası (çevrimdışı vb.); başarılı eşitlemede null.
  String? lastError;

  /// Ayarlar yerel kiple karışmasın diye önekli saklanır; çıkışta silinir.
  static const _prefix = 'api.';

  /// İlk eşitleme bitince tamamlanır (başarısız olsa da).
  Future<void> get firstSync => _first;

  /// Kullanıcı her firmada mükellef (müşavir değil).
  bool get memberOnly => _roles.isNotEmpty && _roles.values.every((r) => r == 'member');

  @override
  Stream<void> get changes => _changes.stream;

  /// Firmaları ve belgeleri sunucudan yeniden okur.
  Future<void> sync() async {
    try {
      final me = await _api.call('GET', 'api/ben') as Map<String, dynamic>;
      final companies = (me['companies'] as List).cast<Map<String, dynamic>>();
      final docs = <String, (Doc, int)>{};
      final local = await _local.settings();
      for (final c in companies) {
        final rows = await _api.call('GET', 'api/firmalar/${c['id']}/belgeler?adet=500') as List;
        for (final r in rows.cast<Map<String, dynamic>>()) {
          final d = _withImage(docFromJson(r), local);
          docs[d.id!] = (d, (r['version'] as num).toInt());
        }
      }
      _companies = [for (final c in companies) companyFromJson(c, uid)];
      _roles
        ..clear()
        ..addAll({for (final c in companies) c['id'] as String: c['role'] as String});
      _docs
        ..clear()
        ..addAll(docs);
      lastError = null;
      for (final e in local.entries.where((e) => e.key.startsWith('${_prefix}img.')).toList()) {
        await _pushImage(e.key.substring('${_prefix}img.'.length));
      }
    } on ApiException catch (e) {
      // Oturum düştüyse ApiClient.onSessionLost uygulamayı yerel kipe döndürür.
      lastError = e.message;
    } finally {
      ready = true;
      _emit();
    }
  }

  void _emit() {
    if (!_changes.isClosed) _changes.add(null);
  }

  @override
  Future<List<Company>> companies() async => _companies;

  @override
  Future<void> saveCompany(Company c) =>
      throw const ApiException('Firma bilgisi müşavirin panelinden değiştirilir.');

  @override
  Future<void> deleteCompany(String id) => throw const ApiException('Firma müşavirin panelinden silinir.');

  @override
  Future<List<Doc>> docs() async => [for (final (d, _) in _docs.values) d];

  @override
  Future<String> saveDoc(Doc d) async {
    var id = d.id!;
    final known = _docs[id];
    if (known == null) {
      if (d.status != DocStatus.draft && d.status != DocStatus.sent) {
        throw const ApiException('Yeni belge yalnız taslak ya da gönderilmiş olabilir.');
      }
      // Telefonun verdiği kimlik istek kimliği olur (yanıt kaybolursa aynı istek çoğalmaz); belge kimliğini sunucu verir.
      final created = await _api.call('POST', 'api/firmalar/${d.companyId}/belgeler', body: {
        'requestId': id,
        'document': fieldsJson(d),
        'source': d.source.name,
        'submit': d.status == DocStatus.sent,
      }) as Map<String, dynamic>;
      id = created['id'] as String;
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
    final known = _docs[d.id];
    if (known != null) await _api.call('DELETE', 'api/belgeler/${d.id}?surum=${known.$2}');
    _docs.remove(d.id);
    final pending = (await _local.settings())['${_prefix}img.${d.id}'];
    await _setImage(d.id!, null);
    if (pending != null) await deleteFile(pending);
  }

  /// Müşavir: mükellef davet kodu üretir (10 karakter, 7 gün, tek kullanımlık).
  Future<String> createInvite(String companyId) async {
    final r = await _api.call('POST', 'api/firmalar/$companyId/davet', body: const <String, Object>{}) as Map<String, dynamic>;
    return r['code'] as String;
  }

  /// Var olan hesapla firmaya katılır; katılınan firmanın kimliği.
  Future<String> join(String code) async {
    final r = await _api.call('POST', 'api/davetler/katil', body: {'code': code.trim()}) as Map<String, dynamic>;
    await sync();
    return r['companyId'] as String;
  }

  // Sunucuya henüz yüklenmemiş görüntünün telefondaki yolu, belge kimliğine göre yerel ayarlarda tutulur.
  Doc _withImage(Doc d, Map<String, String> local) =>
      switch (local['${_prefix}img.${d.id}']) { final path? => d.copyWith(imagePath: () => path), null => d };

  Future<void> _setImage(String id, String? path) => _local.setSetting('${_prefix}img.$id', path);

  /// Bekleyen görüntüyü yükler. Onaylanmış belgenin görüntüsü değişmez: kopya telefonda kalır.
  Future<void> _pushImage(String id) async {
    final key = '${_prefix}img.$id';
    final path = (await _local.settings())[key];
    final known = _docs[id];
    if (path == null || known == null || known.$1.status.booked) return;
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

  @override
  Future<List<Asset>> assets() => _local.assets();
  @override
  Future<void> saveAsset(Asset a) => _local.saveAsset(a);
  @override
  Future<void> deleteAsset(Asset a) => _local.deleteAsset(a);
  @override
  Future<List<(String, Map<String, Object?>)>> records(String kind) => _local.records(kind);
  @override
  Future<void> saveRecord(String kind, String id, Map<String, Object?> data) => _local.saveRecord(kind, id, data);
  @override
  Future<void> deleteRecord(String kind, String companyId, String id) => _local.deleteRecord(kind, companyId, id);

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
    final settings = await _local.settings();
    for (final e in settings.entries.where((e) => e.key.startsWith(_prefix)).toList()) {
      if (e.key.startsWith('${_prefix}img.')) await deleteFile(e.value);
      await _local.setSetting(e.key, null);
    }
    for (final c in _companies) {
      await _local.deleteCompany(c.id!);
    }
  }

  @override
  Future<void> clear() => wipe();

  @override
  Future<void> close() async {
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
  'lines': [for (final l in d.lines) {'rate': l.rate, 'base': l.base, 'vat': l.vat}],
  'total': d.total,
  'payment': d.payment.name,
  'category': d.category.name,
  'uncertain': d.uncertain.toList()..sort(),
  'items': [for (final i in d.items) {'name': i.name, 'qty': i.qty, 'unit': i.unit, 'price': i.price, 'rate': i.rate}],
  'partyAddress': d.partyAddress.isEmpty ? null : d.partyAddress,
  'partyTaxOffice': d.partyTaxOffice.isEmpty ? null : d.partyTaxOffice,
};

String _day(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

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
  date: switch (m['date']) { final String s => DateTime.parse(s), _ => null },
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
      InvoiceItem(name: i['name'] as String, qty: _num(i['qty']), unit: i['unit'] as String? ?? 'Adet', price: _num(i['price']), rate: (i['rate'] as num).toInt()),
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
