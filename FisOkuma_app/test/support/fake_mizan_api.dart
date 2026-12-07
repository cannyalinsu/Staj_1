import 'dart:async';
import 'dart:convert';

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
  final _requests = <String, String>{}; // kullanıcı/istek kimliği → belge
  final requests = <String>[];

  final _access = <String, String>{}; // jeton → kullanıcı
  final _refresh = <String, String>{};
  var _seq = 0;
  var _version = 100;

  /// Sunucuya ulaşılamıyor gibi davran.
  bool offline = false;

  /// Verilirse yenileme yanıtı bu tamamlanana kadar bekler (yolda olan yenileme).
  Completer<void>? holdRefresh;

  late final http.Client client = MockClient(_handle);

  void addUser(String email, String password, {String name = 'Mehmet Demir'}) =>
      users[email] = (password: password, uid: 'u${users.length + 1}', name: name);

  String addCompany(String name, {String bookType = 'balance', bool hasCar = false}) {
    final id = 'c${companies.length + 1}';
    companies[id] = {'id': id, 'name': name, 'taxId': '1234567890', 'bookType': bookType, 'hasCar': hasCar, 'address': '', 'taxOffice': ''};
    members[id] = {};
    return id;
  }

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
    final body = req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>;

    switch ((req.method, path)) {
      case ('POST', 'api/hesap/giris'):
        final u = users[body['email']];
        if (u == null || u.password != body['password']) return _problem(401, 'E-posta ya da şifre hatalı.');
        return _json(200, _tokens(u.uid));
      case ('POST', 'api/hesap/yenile'):
        await holdRefresh?.future;
        final uid = _refresh.remove(body['refreshToken']);
        return uid == null ? http.Response('', 401) : _json(200, _tokens(uid));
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
              if (members[c['id']]!.contains(uid)) {...c, 'role': 'member', 'officeName': 'Yılmaz Müşavirlik'},
          ],
        });
      case ('POST', ['api', 'davetler', 'katil']):
        final company = invites.remove(body['code']);
        if (company == null) return _problem(400, 'Davet kodu geçersiz ya da süresi dolmuş.');
        members[company]!.add(uid);
        return _json(200, {'companyId': company});
      case ('GET', ['api', 'firmalar', final c, 'belgeler']):
        if (!(members[c]?.contains(uid) ?? false)) return _problem(404, null);
        return _json(200, [for (final d in docs.values) if (d['companyId'] == c) d]);
      case ('POST', ['api', 'firmalar', final c, 'belgeler']):
        if (!(members[c]?.contains(uid) ?? false)) return _problem(404, null);
        final key = '$uid/${body['requestId']}';
        final id = body['requestId'] == null ? 'd${++_seq}' : _requests.putIfAbsent(key, () => 'd${++_seq}');
        docs.putIfAbsent(id, () => {
          ...(body['document'] as Map<String, dynamic>),
          'id': id,
          'companyId': c,
          'source': body['source'],
          'status': body['submit'] == true ? 'sent' : 'draft',
          'note': null,
          'createdAt': '2026-12-07T09:00:00+00:00',
          'version': ++_version,
        });
        return _json(201, {'id': id});
    }

    if (segments case ['api', 'belgeler', final id, ...final rest]) {
      final d = docs[id];
      if (d == null || !(members[d['companyId']]?.contains(uid) ?? false)) return _problem(404, null);
      final version = req.method == 'DELETE' ? int.parse(req.url.queryParameters['surum']!) : body['version'];
      if (req.method != 'GET' && version != d['version']) return _problem(400, 'Belge bu arada başka biri tarafından değiştirildi.');
      final status = d['status'];
      switch ((req.method, rest)) {
        case ('GET', []):
          return _json(200, d);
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

  static http.Response _problem(int status, String? detail) =>
      _json(status, {'status': status, 'title': 'Hata', 'detail': ?detail});
}
