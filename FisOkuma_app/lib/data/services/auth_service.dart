/// Mizan sunucusunda girişli kullanıcı.
class AccountUser {
  const AccountUser({required this.uid, this.email, this.displayName});
  final String uid;
  final String? email;
  final String? displayName;
}

/// E-posta + şifre ile giriş. Başarılıysa null, değilse kullanıcıya gösterilecek Türkçe metin döner.
/// Uygulaması Mizan sunucusu (ApiAuth); testler sahtesini verir.
abstract class AuthService {
  AccountUser? get user;

  /// Hesap açarken müşavirin davet kodu gerekir (Mizan sunucusu).
  bool get needsInvite => false;

  /// Şifre yenileme e-postası gönderilebilir.
  bool get canResetPassword => true;

  /// E-postaya bağlantı değil kod gider; yeni şifre uygulamada [confirmReset] ile belirlenir (Mizan sunucusu).
  bool get resetWithCode => false;

  /// E-postadaki kodla yeni şifre belirler. Hata metni ya da null.
  Future<String?> confirmReset(String email, String code, String newPassword) async => 'Bu hesapta kodla yenileme yok.';

  /// Giriş ekranının altındaki "veri nerede" notu.
  String get dataNotice;

  String get passwordHint;

  /// Kurala uymayan şifre için metin; uyuyorsa null.
  String? passwordProblem(String p);

  Future<String?> signIn(String email, String password);
  Future<String?> register(String name, String email, String password, {String invite = ''});
  Future<String?> resetPassword(String email);
  Future<void> signOut();

  /// Hesap silmeden önce şifreyi yeniden doğrular.
  Future<String?> reauthenticate(String password);

  Future<String?> deleteUser();
}
