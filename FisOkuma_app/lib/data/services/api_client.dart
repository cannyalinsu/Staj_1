import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kDebugMode, kIsWeb, kReleaseMode;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

/// Mizan sunucusunun adresi derlemede verilir: `--dart-define=MIZAN_API=https://api.ornek.com`.
/// Verilmezse hata ayıklama derlemesinde Android emülatörü bilgisayardaki sunucuya bağlanır (10.0.2.2 =
/// bilgisayarın localhost'u, `Mizan.Api` http profili). Adres yoksa uygulama yalnız hesapsız (bu telefonda) açılır.
final String apiBaseUrl = _definedApi.isNotEmpty
    ? _definedApi
    : (kDebugMode && !kIsWeb && defaultTargetPlatform == TargetPlatform.android ? 'http://10.0.2.2:5255' : '');

const _definedApi = String.fromEnvironment('MIZAN_API');

/// Sunucunun reddettiği ya da ulaşılamayan istek; [message] kullanıcıya gösterilir.
class ApiException implements Exception {
  const ApiException(this.message, {this.status});
  final String message;
  final int? status;

  @override
  String toString() => message;
}

/// Oturum düştü (çıkış başka cihazdan yapıldı, şifre değişti ya da yenileme jetonu süresi doldu).
class SessionLost extends ApiException {
  const SessionLost() : super('Oturumun kapandı. Yeniden giriş yap.', status: 401);
}

/// Giriş jetonları ve kullanıcı bilgisi.
class Session {
  const Session({
    required this.access,
    required this.refresh,
    required this.expires,
    this.uid = '',
    this.email = '',
    this.name = '',
  });

  final String access;
  final String refresh;

  /// Erişim jetonunun bitişi (sunucudan gelen süreye göre).
  final DateTime expires;
  final String uid;
  final String email;
  final String name;

  Session withUser(String uid, String email, String name) =>
      Session(access: access, refresh: refresh, expires: expires, uid: uid, email: email, name: name);

  Map<String, Object> toJson() => {
    'a': access,
    'r': refresh,
    'e': expires.millisecondsSinceEpoch,
    'u': uid,
    'm': email,
    'n': name,
  };

  factory Session.fromJson(Map<String, dynamic> m) => Session(
    access: m['a'] as String,
    refresh: m['r'] as String,
    expires: DateTime.fromMillisecondsSinceEpoch((m['e'] as num).toInt()),
    uid: m['u'] as String? ?? '',
    email: m['m'] as String? ?? '',
    name: m['n'] as String? ?? '',
  );
}

/// Jetonların saklandığı yer. Telefonda Keystore/Keychain ile şifreli ([SecureSessionVault]).
abstract class SessionVault {
  Future<Session?> read();
  Future<void> write(Session s);
  Future<void> clear();
}

class SecureSessionVault implements SessionVault {
  SecureSessionVault([FlutterSecureStorage? storage]) : _storage = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _storage;
  static const _key = 'mizan.oturum';

  @override
  Future<Session?> read() async {
    final raw = await _storage.read(key: _key);
    if (raw == null) return null;
    try {
      return Session.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } on Object {
      await clear(); // bozuk kayıt: yeniden giriş istenir
      return null;
    }
  }

  @override
  Future<void> write(Session s) => _storage.write(key: _key, value: jsonEncode(s.toJson()));

  @override
  Future<void> clear() => _storage.delete(key: _key);
}

class MemorySessionVault implements SessionVault {
  Session? value;

  @override
  Future<Session?> read() async => value;

  @override
  Future<void> write(Session s) async => value = s;

  @override
  Future<void> clear() async => value = null;
}

/// Mizan sunucusuyla JSON konuşur. Erişim jetonu bitmek üzereyse ya da sunucu 401 derse yenileme
/// jetonuyla bir kez yeniler; yenileme reddedilirse oturumu siler ve [SessionLost] atar.
class ApiClient {
  ApiClient(String baseUrl, this._vault, {http.Client? client, DateTime Function()? now, bool release = kReleaseMode})
    : _base = Uri.parse(baseUrl.endsWith('/') ? baseUrl : '$baseUrl/'),
      _http = client ?? http.Client(),
      _now = now ?? DateTime.now {
    // Şifre, jeton ve belgeler düz metin gitmesin: yayın derlemesi yalnız HTTPS sunucuya bağlanır.
    if (release && _base.scheme != 'https') throw StateError('MIZAN_API https ile başlamalı.');
  }

  final Uri _base;
  final SessionVault _vault;
  final http.Client _http;
  final DateTime Function() _now;
  static const _timeout = Duration(seconds: 20);

  Session? _session;
  Future<Session>? _refreshing;

  /// Oturum düşünce (yenileme reddedildi) çağrılır; uygulama yerel kipe döner.
  void Function()? onSessionLost;

  Session? get session => _session;

  /// Açılışta kayıtlı oturumu yükler.
  Future<Session?> restore() async => _session = await _vault.read();

  Future<void> login(String email, String password) async {
    final tokens = await _send('POST', 'api/hesap/giris', body: {'email': email.trim(), 'password': password}, auth: false);
    await _start(tokens);
  }

  /// Davet koduyla hesap açar (aydınlatma metni onayı ekranda alınır).
  Future<void> register(String name, String email, String password, String invite) async {
    final tokens = await _send('POST', 'api/hesap/kayit', auth: false, body: {
      'displayName': name.trim(),
      'email': email.trim(),
      'password': password,
      'inviteCode': invite.trim(),
      'acceptPrivacy': true,
    });
    await _start(tokens);
  }

  /// Şifremi unuttum: hesap varsa e-postaya 6 haneli kod gider (sunucu her durumda aynı yanıtı verir).
  Future<void> forgotPassword(String email) =>
      _send('POST', 'api/hesap/sifre-unuttum', body: {'email': email.trim()}, auth: false);

  /// E-postadaki kodla yeni şifre; sunucu tüm oturumları kapatır.
  Future<void> resetPassword(String email, String code, String newPassword) => _send('POST', 'api/hesap/sifre-yenile',
      body: {'email': email.trim(), 'code': code.trim(), 'newPassword': newPassword}, auth: false);

  /// Sunucuda tüm cihazlardaki oturumu kapatır. Bu cihazdaki jetonlar önce silinir: sunucuya ulaşılamasa
  /// ya da arada bir yenileme bitse de geri gelmez (bkz. [_doRefresh]).
  Future<void> logout() async {
    final s = _session;
    _session = null;
    await _vault.clear();
    if (s == null) return;
    try {
      await _send('POST', 'api/hesap/cikis', token: s.access);
    } on ApiException {
      // çevrimdışı ya da jeton süresi dolmuş: sunucudaki erişim jetonu en çok 30 dakika daha geçerli kalır;
      // yenileme jetonu cihazda olmadığından uzatılamaz.
    }
  }

  /// Hesabı şifreyle kalıcı olarak siler; başarılıysa bu cihazdaki jetonlar da silinir.
  Future<void> deleteAccount(String password) async {
    await call('POST', 'api/hesap/sil', body: {'password': password});
    _session = null;
    await _vault.clear();
  }

  /// Jetonlu istek. Gövde JSON; cevap çözülmüş JSON (boşsa null).
  Future<Object?> call(String method, String path, {Object? body}) =>
      _authed((token) => _send(method, path, body: body, token: token));

  /// Jetonlu JPEG yükleme (gövde ham bayt); cevap çözülmüş JSON.
  Future<Object?> upload(String method, String path, Uint8List jpeg) =>
      _authed((token) => _send(method, path, jpeg: jpeg, token: token));

  /// Jetonlu indirme; cevap ham bayt.
  Future<Uint8List> download(String path) async =>
      await _authed((token) => _send('GET', path, token: token, binary: true)) as Uint8List;

  Future<Object?> _authed(Future<Object?> Function(String token) send) async {
    var s = _session ?? (throw const SessionLost());
    if (!_now().isBefore(s.expires.subtract(const Duration(seconds: 60)))) s = await _refresh();
    try {
      return await send(s.access);
    } on ApiException catch (e) {
      if (e.status != 401) rethrow;
      final fresh = await _refresh();
      return send(fresh.access);
    }
  }

  Future<void> _start(Object? tokens) async {
    _session = _tokens(tokens, null);
    final me = await call('GET', 'api/ben') as Map<String, dynamic>;
    _session = _session!.withUser(me['id'] as String, me['email'] as String? ?? '', me['displayName'] as String? ?? '');
    await _vault.write(_session!);
  }

  Session _tokens(Object? json, Session? previous) {
    final m = json as Map<String, dynamic>;
    return Session(
      access: m['accessToken'] as String,
      refresh: m['refreshToken'] as String,
      expires: _now().add(Duration(seconds: (m['expiresIn'] as num).toInt())),
      uid: previous?.uid ?? '',
      email: previous?.email ?? '',
      name: previous?.name ?? '',
    );
  }

  /// Aynı anda gelen istekler tek yenilemeyi bekler (yenileme jetonu tek kullanımlık).
  Future<Session> _refresh() => _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);

  Future<Session> _doRefresh() async {
    final old = _session ?? (throw const SessionLost());
    try {
      final json = await _send('POST', 'api/hesap/yenile', body: {'refreshToken': old.refresh}, auth: false);
      // Bu arada çıkış yapıldıysa yeni jeton yazılmaz.
      if (!identical(_session, old)) throw const SessionLost();
      _session = _tokens(json, old);
      await _vault.write(_session!);
      return _session!;
    } on SessionLost {
      rethrow;
    } on ApiException catch (e) {
      if (e.status != 401) rethrow; // ağ hatası: oturum durur, sonra yeniden denenir
      _session = null;
      await _vault.clear();
      onSessionLost?.call();
      throw const SessionLost();
    }
  }

  Future<Object?> _send(String method, String path,
      {Object? body, Uint8List? jpeg, String? token, bool auth = true, bool binary = false}) async {
    final request = http.Request(method, _base.resolve(path))
      ..headers['Accept'] = binary ? 'image/jpeg' : 'application/json'
      ..followRedirects = false;
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json; charset=utf-8';
      request.body = jsonEncode(body);
    } else if (jpeg != null) {
      request.headers['Content-Type'] = 'image/jpeg';
      request.bodyBytes = jpeg;
    }
    final http.Response response;
    try {
      response = await http.Response.fromStream(await _http.send(request).timeout(_timeout)).timeout(_timeout);
    } on TimeoutException {
      throw const ApiException('Sunucu cevap vermedi. İnternet bağlantını kontrol edip tekrar dene.');
    } on http.ClientException {
      throw const ApiException('Sunucuya ulaşılamadı. İnternet bağlantını kontrol et.');
    }
    final ok = response.statusCode >= 200 && response.statusCode < 300;
    if (ok && binary) return response.bodyBytes;
    final text = utf8.decode(response.bodyBytes, allowMalformed: true);
    if (ok) return text.isEmpty ? null : jsonDecode(text);
    throw ApiException(_problem(response.statusCode, text), status: response.statusCode);
  }

  /// Sunucunun Türkçe iletisi (ProblemDetails: detail ya da alan hataları); yoksa duruma göre genel metin.
  static String _problem(int status, String text) {
    try {
      final m = jsonDecode(text) as Map<String, dynamic>;
      final errors = m['errors'];
      if (errors is Map && errors.isNotEmpty) {
        return [for (final v in errors.values) ...(v as List).cast<String>()].join(' ');
      }
      if (m['detail'] case final String detail when detail.isNotEmpty) return detail;
    } on Object {
      // gövde JSON değil
    }
    return switch (status) {
      401 => 'Oturumun kapandı. Yeniden giriş yap.',
      404 => 'Kayıt bulunamadı. Silinmiş ya da erişimin kaldırılmış olabilir.',
      429 => 'Çok fazla deneme. Biraz sonra tekrar dene.',
      >= 500 => 'Sunucuda bir sorun oldu. Biraz sonra tekrar dene.',
      _ => 'İstek kabul edilmedi ($status).',
    };
  }
}
