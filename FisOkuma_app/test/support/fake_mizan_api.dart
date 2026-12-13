import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Mizan sunucusunun (Mizan.Api) bellekte çalışan taklidi: jetonlar, sürümler ve durum geçişleri
/// gerçeğiyle aynı kurallarla. Gerçek sunucuyla uyum ayrıca canlı denemeyle (api_live_test) doğrulanır.
class FakeMizanApi {
  final users = <String, ({String password, String uid, String name})>{};
  final companies = <String, Map<String, Object?>>{};
  final members = <String, Set<String>>{}; // firma → kullanıcılar
  final docs = <String, Map<String, Object?>>{};
  final invites = <String, String>{}; // kod → firma
  final staffInvites = <String>{}; // çalışan davet kodları (tek büro)
  final owners = <String>{}; // büro sahibi kullanıcılar: büronun bütün firmalarını görür
  final staff = <String>{}; // büroya katılan çalışanlar: yalnız atandıkları firmayı görür
  final assignments = <String, Set<String>>{}; // firma → atanmış çalışanlar
  final images = <String, Uint8List>{}; // belge → JPEG
  final records = <String, Map<String, Map<String, dynamic>>>{}; // firma/tür → kimlik → içerik
  final resetCodes = <String, String>{}; // e-posta → gönderilen kod
  final docRequests = <String, Map<String, Object?>>{}; // belge isteği (müşavirin istediği eksik belge)
  final _requests = <String, String>{}; // kullanıcı/istek kimliği → belge
  final requests = <String>[];

  final _access = <String, String>{}; // jeton → kullanıcı
  final _refresh = <String, String>{};
  var _seq = 0;
  var _version = 100;

  /// Sunucuya ulaşılamıyor gibi davran.
  bool offline = false;

  /// Bir sonraki belge ekleme sunucuya ulaşır ama yanıtı kaybolur (zaman aşımı gibi).
  bool loseNextCreateResponse = false;

  /// Kayıt yazımları ağda kopar (okumalar çalışır).
  bool dropRecordWrites = false;

  /// Verilirse kayıt yazımları ve silmeleri bu durum koduyla reddedilir (503 geçici, 400 geçersiz içerik, 409 dönem kilitli).
  int? recordWriteStatus;

  /// Görüntü yüklemesini sunucu hatasıyla reddet.
  bool failImages = false;

  /// Verilirse yenileme yanıtı bu tamamlanana kadar bekler (yolda olan yenileme).
  Completer<void>? holdRefresh;

  late final http.Client client = MockClient(_handle);

  void addUser(String email, String password, {String name = 'Mehmet Demir'}) =>
      users[email] = (password: password, uid: 'u${users.length + 1}', name: name);

  String addCompany(String name, {String bookType = 'balance', bool hasCar = false}) {
    final id = 'c${companies.length + 1}';
    companies[id] = {
      'id': id,
      'name': name,
      'taxId': '1234567890',
      'bookType': bookType,
      'hasCar': hasCar,
      'address': '',
      'taxOffice': '',
      'version': ++_version,
    };
    members[id] = {};
    return id;
  }

  /// Müşavir (web'de) firmadan belge ister; isteğin kimliği döner.
  String addRequest(String company, String title, {String? note, String? due}) {
    final id = 'r${++_seq}';
    docRequests[id] = {
      'id': id,
      'companyId': company,
      'companyName': companies[company]!['name'],
      'title': title,
      'note': note,
      'due': due,
      'status': 'open',
      'cancelled': false,
      'documentId': null,
      'reply': null,
      'createdAt': '2026-12-10T09:00:00+00:00',
      'version': ++_version,
    };
    return id;
  }

  /// Firmayı görür: üyesi, atanmış çalışanı ya da büro sahibi.
  bool _sees(String uid, String company) =>
      companies.containsKey(company) &&
      (owners.contains(uid) || (members[company]?.contains(uid) ?? false) || (assignments[company]?.contains(uid) ?? false));

  String _uidName(String uid) => users.values.firstWhere((u) => u.uid == uid).name;
  String _uidEmail(String uid) => users.entries.firstWhere((e) => e.value.uid == uid).key;

  /// Tüm erişim jetonlarını geçersiz kılar (süre doldu gibi); yenileme jetonları geçerli kalır.
  void expireAccess() => _access.clear();

  Map<String, Object> _tokens(String uid) {
    final a = 'a${++_seq}', r = 'r${++_seq}';
    _access[a] = uid;
    _refresh[r] = uid;
    return {'tokenType': 'Bearer', 'accessToken': a, 'expiresIn': 1800, 'refreshToken': r};
  }

  Future<http.Response> _handle(http.Request req) async {
    if (offline) throw http.ClientException('bağlantı yok');
    final path = req.url.path.replaceFirst(RegExp('^/'), '');
    requests.add('${req.method} $path${req.url.hasQuery ? '?${req.url.query}' : ''}');
    final binary = req.headers['Content-Type'] == 'image/jpeg';
    final body = binary || req.bodyBytes.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>;

    switch ((req.method, path)) {
      case ('POST', 'api/hesap/giris'):
        final u = users[body['email']];
        if (u == null || u.password != body['password']) return _problem(401, 'E-posta ya da şifre hatalı.');
        return _json(200, _tokens(u.uid));
      case ('POST', 'api/hesap/yenile'):
        await holdRefresh?.future;
        final uid = _refresh.remove(body['refreshToken']);
        return uid == null ? http.Response('', 401) : _json(200, _tokens(uid));
      case ('POST', 'api/hesap/sifre-unuttum'):
        if (users.containsKey(body['email'])) resetCodes[body['email'] as String] = '${100000 + _seq++}';
        return http.Response('', 204);
      case ('POST', 'api/hesap/sifre-yenile'):
        final email = body['email'] as String;
        if (resetCodes[email] == null || resetCodes[email] != body['code']) {
          return _json(400, {
            'errors': {
              'code': ['Kod hatalı ya da süresi dolmuş.'],
            },
          });
        }
        resetCodes.remove(email);
        final u = users[email]!;
        users[email] = (password: body['newPassword'] as String, uid: u.uid, name: u.name);
        _access.removeWhere((_, v) => v == u.uid);
        _refresh.removeWhere((_, v) => v == u.uid);
        return http.Response('', 204);
      case ('POST', 'api/hesap/kayit'):
        final company = invites.remove(body['inviteCode']);
        if (company == null) return _json(400, {'errors': {'InviteCode': ['Davet kodu geçersiz ya da süresi dolmuş.']}});
        addUser(body['email'] as String, body['password'] as String, name: body['displayName'] as String);
        final uid = users[body['email']]!.uid;
        members[company]!.add(uid);
        return _json(200, _tokens(uid));
    }

    final uid = _access[req.headers['Authorization']?.replaceFirst('Bearer ', '')];
    if (uid == null) return http.Response('', 401);
    final segments = path.split('/');

    switch ((req.method, segments)) {
      case ('POST', ['api', 'hesap', 'sil']):
        final email = users.entries.firstWhere((e) => e.value.uid == uid).key;
        if (users[email]!.password != body['password']) return _problem(400, 'Şifre yanlış.');
        users.remove(email);
        for (final m in members.values) {
          m.remove(uid);
        }
        _access.removeWhere((_, v) => v == uid);
        _refresh.removeWhere((_, v) => v == uid);
        return http.Response('', 204);
      case ('POST', ['api', 'hesap', 'cikis']):
        _access.removeWhere((_, v) => v == uid);
        _refresh.removeWhere((_, v) => v == uid);
        return http.Response('', 204);
      case ('GET', ['api', 'ben']):
        final user = users.values.firstWhere((u) => u.uid == uid);
        final email = users.entries.firstWhere((e) => e.value.uid == uid).key;
        return _json(200, {
          'id': uid,
          'displayName': user.name,
          'email': email,
          'companies': [
            for (final c in companies.values)
              if (owners.contains(uid))
                {...c, 'role': 'officeOwner', 'officeName': 'Yılmaz Müşavirlik'}
              else if (assignments[c['id']]?.contains(uid) ?? false)
                {...c, 'role': 'assignedStaff', 'officeName': 'Yılmaz Müşavirlik'}
              else if (members[c['id']]!.contains(uid))
                {...c, 'role': 'member', 'officeName': 'Yılmaz Müşavirlik'},
          ],
        });
      case ('POST', ['api', 'davetler', 'katil']) when staffInvites.remove(body['code']):
        staff.add(uid);
        return _json(200, {'companyId': 'o1', 'kind': 'office', 'name': 'Yılmaz Müşavirlik'});
      case ('POST', ['api', 'firmalar']):
        if (!owners.contains(uid)) return _problem(400, 'Firma eklemek için bir müşavir bürosunun sahibi olmalısın.');
        final id = addCompany(body['name'] as String, bookType: body['bookType'] as String, hasCar: body['hasCar'] as bool);
        companies[id]!.addAll({'taxId': body['taxId'], 'address': body['address'], 'taxOffice': body['taxOffice']});
        return _json(200, {'id': id});
      case ('PUT', ['api', 'firmalar', final c]):
        if (!_sees(uid, c)) return _problem(404, null);
        if (!owners.contains(uid) && !(assignments[c]?.contains(uid) ?? false)) {
          return _problem(400, 'Firma bilgilerini yalnız müşavir bürosu değiştirebilir.');
        }
        if (body['version'] != companies[c]!['version']) {
          return _problem(400, 'Firma bu arada başka biri tarafından değiştirildi. Sayfayı yenileyip tekrar deneyin.');
        }
        companies[c]!.addAll({
          for (final k in ['name', 'taxId', 'bookType', 'hasCar', 'address', 'taxOffice']) k: body[k],
          'version': ++_version,
        });
        return http.Response('', 204);
      case ('DELETE', ['api', 'firmalar', final c]):
        if (!_sees(uid, c)) return _problem(404, null);
        if (!owners.contains(uid)) return _problem(400, 'Firmayı yalnız büro sahibi silebilir.');
        if (members[c]!.isNotEmpty) return _problem(400, 'Mükellefi bağlı firma silinemez: mükellefin telefonunda gönderilmemiş fişi olabilir.');
        if (int.tryParse(req.url.queryParameters['surum'] ?? '') != companies[c]!['version']) {
          return _problem(400, 'Firma bu arada başka biri tarafından değiştirildi. Sayfayı yenileyip tekrar deneyin.');
        }
        if (docs.values.any((d) => d['companyId'] == c) || records.entries.any((e) => e.key.startsWith('$c/') && e.value.isNotEmpty)) {
          return _problem(400, 'Belgesi ya da kaydı (demirbaş, personel, cari) olan firma silinemez: yasal saklama süresi boyunca kalır.');
        }
        companies.remove(c);
        members.remove(c);
        assignments.remove(c);
        return http.Response('', 204);
      case ('GET', ['api', 'burolar']):
        if (!owners.contains(uid)) return _json(200, const <Object>[]);
        return _json(200, [
          {
            'id': 'o1',
            'name': 'Yılmaz Müşavirlik',
            'activeInvites': staffInvites.length,
            'staff': [
              for (final s in staff)
                {
                  'id': s,
                  'displayName': _uidName(s),
                  'email': _uidEmail(s),
                  'companies': assignments.values.where((a) => a.contains(s)).length,
                },
            ],
          },
        ]);
      case ('POST', ['api', 'burolar', final o, 'davet']):
        if (o != 'o1' || !owners.contains(uid)) return _problem(404, null);
        final code = 'S${(++_seq).toString().padLeft(9, '0')}';
        staffInvites.add(code);
        return _json(200, {'code': code, 'expiresAt': '2026-12-15T09:00:00+00:00'});
      case ('DELETE', ['api', 'burolar', final o, 'calisanlar', final s]):
        if (o != 'o1' || !owners.contains(uid)) return _problem(404, null);
        if (!staff.remove(s)) return _problem(400, 'Bu kişi büronun çalışanı değil.');
        for (final a in assignments.values) {
          a.remove(s);
        }
        return http.Response('', 204);
      case ('GET', ['api', 'firmalar', final c, 'calisanlar']):
        if (!companies.containsKey(c) || !owners.contains(uid)) return _problem(404, null);
        return _json(200, [
          for (final s in staff)
            {'id': s, 'displayName': _uidName(s), 'email': _uidEmail(s), 'assigned': assignments[c]?.contains(s) ?? false},
        ]);
      case ('PUT', ['api', 'firmalar', final c, 'calisanlar', final s]):
        if (!companies.containsKey(c) || !owners.contains(uid)) return _problem(404, null);
        if (!staff.contains(s)) return _problem(400, 'Bu kişi büronun çalışanı değil.');
        final set = assignments.putIfAbsent(c, () => {});
        body['assigned'] == true ? set.add(s) : set.remove(s);
        return http.Response('', 204);
      case ('POST', ['api', 'davetler', 'katil']):
        final company = invites.remove(body['code']);
        if (company == null) return _problem(400, 'Davet kodu geçersiz ya da süresi dolmuş.');
        members[company]!.add(uid);
        return _json(200, {'companyId': company, 'kind': 'company', 'name': companies[company]!['name']});
      case ('GET', ['api', 'istekler']):
        final firma = req.url.queryParameters['firma'];
        return _json(200, [
          for (final r in docRequests.values)
            if (_sees(uid, r['companyId'] as String) && (firma == null || r['companyId'] == firma)) r,
        ]);
      case ('POST', ['api', 'istekler', final id, 'yanit']):
        final r = docRequests[id];
        if (r == null || !_sees(uid, r['companyId'] as String)) return _problem(404, null);
        if (body['version'] != r['version']) return _problem(400, 'İstek bu arada değişti. Sayfayı yenileyip tekrar deneyin.');
        if (r['status'] != 'open') return _problem(400, 'Bu istek artık yanıt beklemiyor.');
        final docId = body['documentId'] as String?;
        final reply = (body['reply'] as String?)?.trim();
        if (docId == null && (reply == null || reply.isEmpty)) return _problem(400, 'Bir belge seçin ya da not yazın.');
        if (docId != null && docs[docId]?['companyId'] != r['companyId']) return _problem(400, 'Seçilen belge bulunamadı.');
        r
          ..['status'] = 'answered'
          ..['documentId'] = docId
          ..['reply'] = reply == null || reply.isEmpty ? null : reply
          ..['version'] = ++_version;
        return _json(200, r);
      case ('GET', ['api', 'firmalar', final c, 'belgeler']):
        if (!_sees(uid, c)) return _problem(404, null);
        return _json(200, [
          for (final d in docs.values)
            if (d['companyId'] == c) d,
        ]);
      case ('POST', ['api', 'firmalar', final c, 'belgeler']):
        if (!_sees(uid, c)) return _problem(404, null);
        final key = '$uid/${body['requestId']}';
        final id = body['requestId'] == null ? 'd${++_seq}' : _requests.putIfAbsent(key, () => 'd${++_seq}');
        docs.putIfAbsent(
          id,
          () => {
            ...(body['document'] as Map<String, dynamic>),
            'id': id,
            'companyId': c,
            'source': body['source'],
            'status': body['submit'] == true ? 'sent' : 'draft',
            'note': null,
            'hasImage': false,
            'createdAt': '2026-12-07T09:00:00+00:00',
            'version': ++_version,
          },
        );
        if (loseNextCreateResponse) {
          loseNextCreateResponse = false;
          throw http.ClientException('yanıt kayboldu');
        }
        return _json(201, {'id': id});
    }

    if (segments case ['api', 'firmalar', final c, 'kayitlar', final kind, ...final rest]) {
      if (!_sees(uid, c) || !const {'demirbas', 'personel', 'cari'}.contains(kind)) return _problem(404, null);
      final table = records.putIfAbsent('$c/$kind', () => {});
      switch ((req.method, rest)) {
        case ('GET', []):
          return _json(200, [
            for (final e in table.entries) {'id': e.key, 'data': e.value, 'updatedAt': '2026-12-07T09:00:00+00:00'},
          ]);
        case ('PUT', [final id]):
          if (dropRecordWrites) throw http.ClientException('bağlantı koptu');
          if (recordWriteStatus case final status?) return _problem(status, 'Kayıt geçersiz.');
          if (!RegExp(r'^[0-9a-f]{8}-([0-9a-f]{4}-){3}[0-9a-f]{12}$').hasMatch(id)) return _problem(404, null);
          table[id] = body['data'] as Map<String, dynamic>;
          return http.Response('', 204);
        case ('DELETE', [final id]):
          if (recordWriteStatus case final status?) return _problem(status, 'Kayıt geçersiz.');
          table.remove(id);
          return http.Response('', 204);
      }
    }

    if (segments case ['api', 'belgeler', final id, ...final rest]) {
      final d = docs[id];
      if (d == null || !_sees(uid, d['companyId'] as String)) return _problem(404, null);
      final version = req.method == 'DELETE' || rest.firstOrNull == 'gorsel'
          ? int.tryParse(req.url.queryParameters['surum'] ?? '')
          : body['version'];
      if (req.method != 'GET' && version != d['version']) return _problem(400, 'Belge bu arada başka biri tarafından değiştirildi.');
      final status = d['status'];
      switch ((req.method, rest)) {
        case ('GET', []):
          return _json(200, d);
        case ('GET', ['gorsel']):
          final jpeg = images[id];
          return jpeg == null ? _problem(404, null) : http.Response.bytes(jpeg, 200, headers: {'content-type': 'image/jpeg'});
        case ('PUT', ['gorsel']):
          if (failImages) return _problem(503, null);
          if (!binary) return _problem(415, 'Görüntü image/jpeg olarak gönderilmeli.');
          if (status == 'approved') return _problem(400, 'Onaylanmış belgenin görüntüsü değiştirilemez.');
          images[id] = req.bodyBytes;
          d['hasImage'] = true;
        case ('PUT', []):
          if (status == 'sent' || status == 'approved') return _problem(400, 'Müşavire gönderilmiş belge değiştirilemez.');
          d.addAll(body['document'] as Map<String, dynamic>);
        case ('DELETE', []):
          if (status != 'draft') return _problem(400, 'Yalnız taslak silinebilir.');
          docs.remove(id);
          return http.Response('', 204);
        case ('POST', ['gonder']):
          if (status == 'sent' || status == 'approved') return _problem(400, 'Belge zaten gönderilmiş.');
          d['status'] = 'sent';
        default:
          return _problem(404, null); // mükellef karar veremez
      }
      d['version'] = ++_version;
      return _json(200, {'version': d['version']});
    }
    return http.Response('', 404);
  }

  static http.Response _json(int status, Object body) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json; charset=utf-8'});

  static http.Response _problem(int status, String? detail) => _json(status, {'status': status, 'title': 'Hata', 'detail': ?detail});
}
