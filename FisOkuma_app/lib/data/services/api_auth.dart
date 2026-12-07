import 'api_client.dart';
import 'auth_service.dart';

/// Mizan sunucusuyla giriş. Mükellef hesabı müşavirin verdiği davet koduyla açılır.
class ApiAuth extends AuthService {
  ApiAuth(this.api);
  final ApiClient api;

  /// Sunucudaki kural (IdentityRules): en az 10 karakter, karakter türü şartı yok.
  static const minPassword = 10;

  @override
  AccountUser? get user => switch (api.session) {
    final s? when s.uid.isNotEmpty => AccountUser(uid: s.uid, email: s.email, displayName: s.name),
    _ => null,
  };

  @override
  bool get needsInvite => true;

  @override
  bool get canResetPassword => true;

  @override
  bool get resetWithCode => true;

  @override
  String get dataNotice =>
      'Belgeler Mizan sunucusunda tutulur. Her firmayı yalnız müşaviri ve firmanın kendi kullanıcıları görür.';

  @override
  String get passwordHint => 'En az $minPassword karakter';

  @override
  String? passwordProblem(String p) => p.length < minPassword ? 'Şifre en az $minPassword karakter olmalı.' : null;

  @override
  Future<String?> signIn(String email, String password) => _run(() => api.login(email, password));

  @override
  Future<String?> register(String name, String email, String password, {String invite = ''}) async {
    if (invite.trim().isEmpty) return 'Müşavirinin verdiği davet kodunu yaz.';
    return passwordProblem(password) ?? await _run(() => api.register(name, email, password, invite));
  }

  @override
  Future<String?> resetPassword(String email) async {
    if (email.trim().isEmpty) return 'Önce e-posta adresini yaz.';
    return _run(() => api.forgotPassword(email));
  }

  /// Başarılıysa tüm cihazlardaki oturumlar kapanır; yeni şifreyle giriş yapılır.
  @override
  Future<String?> confirmReset(String email, String code, String newPassword) async {
    if (!RegExp(r'^\d{6}$').hasMatch(code.trim())) return 'E-postadaki 6 haneli kodu yaz.';
    return passwordProblem(newPassword) ?? await _run(() => api.resetPassword(email, code, newPassword));
  }

  @override
  Future<void> signOut() => api.logout();

  /// Sunucuda şifre yeniden sorularak silinir ([deleteAccount]); bu iki adım Firebase akışı içindir.
  @override
  Future<String?> reauthenticate(String password) async => null;

  @override
  Future<String?> deleteUser() async => 'Hesap şifreyle silinir.';

  /// Hesabı kalıcı olarak siler. Eklenen belgeler firmanın kaydıdır, firmada kalır.
  Future<String?> deleteAccount(String password) => _run(() => api.deleteAccount(password));

  Future<String?> _run(Future<void> Function() f) async {
    try {
      await f();
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }
}
