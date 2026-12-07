import 'package:firebase_auth/firebase_auth.dart';

/// Girişli kullanıcı (Firebase ya da Mizan sunucusu).
class AccountUser {
  const AccountUser({required this.uid, this.email, this.displayName});
  final String uid;
  final String? email;
  final String? displayName;
}

/// E-posta + şifre ile giriş. Başarılıysa null, değilse kullanıcıya gösterilecek Türkçe metin döner.
/// İki uygulama: Firebase ([FirebaseAuthService]) ve Mizan sunucusu (ApiAuth).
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

class FirebaseAuthService extends AuthService {
  FirebaseAuthService({FirebaseAuth? auth}) : _auth = auth ?? FirebaseAuth.instance;
  final FirebaseAuth _auth;

  @override
  AccountUser? get user => switch (_auth.currentUser) {
    final u? => AccountUser(uid: u.uid, email: u.email, displayName: u.displayName),
    null => null,
  };

  @override
  String get dataNotice =>
      "Belgeler Avrupa'daki sunucuda tutulur; e-posta adresin giriş için ABD'de de işlenebilir. "
      'Her firmayı yalnız müşaviri ve firmanın kendi kullanıcıları görür.';

  @override
  String get passwordHint => 'En az 8 karakter, harf ve rakam';

  @override
  Future<String?> signIn(String email, String password) =>
      _run(() => _auth.signInWithEmailAndPassword(email: email.trim(), password: password));

  /// Mali veri için Firebase'in 6 karakterinden sıkı: en az 8 karakter, harf ve rakam.
  @override
  String? passwordProblem(String p) =>
      p.length < 8 || !p.contains(RegExp(r'[0-9]')) || !p.contains(RegExp(r'[A-Za-zÇĞİÖŞÜçğıöşü]'))
          ? 'Şifre en az 8 karakter olmalı, harf ve rakam içermeli.'
          : null;

  @override
  Future<String?> register(String name, String email, String password, {String invite = ''}) async =>
      passwordProblem(password) ?? await _register(name, email, password);

  Future<String?> _register(String name, String email, String password) => _run(() async {
    final c = await _auth.createUserWithEmailAndPassword(email: email.trim(), password: password);
    await c.user?.updateDisplayName(name.trim());
  });

  @override
  Future<String?> resetPassword(String email) => _run(() => _auth.sendPasswordResetEmail(email: email.trim()));

  @override
  Future<void> signOut() => _auth.signOut();

  /// Firebase silme için yakın zamanda giriş ister.
  @override
  Future<String?> reauthenticate(String password) => _run(() async {
    final u = _auth.currentUser;
    if (u?.email == null) throw FirebaseAuthException(code: 'user-not-found');
    await u!.reauthenticateWithCredential(EmailAuthProvider.credential(email: u.email!, password: password));
  });

  @override
  Future<String?> deleteUser() => _run(() async => _auth.currentUser?.delete());

  Future<String?> _run(Future<void> Function() f) async {
    try {
      await f();
      return null;
    } on FirebaseAuthException catch (e) {
      return switch (e.code) {
        'invalid-email' => 'E-posta adresi geçersiz.',
        'user-not-found' || 'wrong-password' || 'invalid-credential' => 'E-posta ya da şifre yanlış.',
        'email-already-in-use' => 'Bu e-postayla zaten hesap var; giriş yap.',
        'weak-password' => 'Şifre en az 8 karakter olmalı, harf ve rakam içermeli.',
        'network-request-failed' => 'İnternet bağlantısı yok.',
        'requires-recent-login' => 'Güvenlik için çıkış yapıp yeniden giriş yap, sonra tekrar dene.',
        'too-many-requests' => 'Çok fazla deneme. Biraz sonra tekrar dene.',
        'operation-not-allowed' || 'configuration-not-found' => 'E-posta ile giriş Firebase konsolunda henüz açılmamış.',
        _ when '${e.message}'.contains('CONFIGURATION_NOT_FOUND') => 'E-posta ile giriş Firebase konsolunda henüz açılmamış.',
        _ => 'Giriş yapılamadı (${e.code}).',
      };
    }
  }
}

/// Firebase'i açar, bulut hizmetini kurar. Açılamazsa (bozuk google-services.json, Play hizmetleri yok vb.)
/// null döner: uygulama çökmez, yalnız yerel kipte açılır.
Future<T?> tryCloud<T>(Future<void> Function() init, T Function() create, {void Function(Object, StackTrace)? onError}) async {
  try {
    await init();
    return create();
  } catch (e, s) {
    onError?.call(e, s);
    return null;
  }
}
