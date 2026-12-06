import 'package:firebase_auth/firebase_auth.dart';

/// E-posta + şifre ile giriş. Hata metinleri Türkçe döner.
class AuthService {
  AuthService({FirebaseAuth? auth}) : _auth = auth ?? FirebaseAuth.instance;
  final FirebaseAuth _auth;

  User? get user => _auth.currentUser;

  /// Başarılıysa null, değilse kullanıcıya gösterilecek metin.
  Future<String?> signIn(String email, String password) =>
      _run(() => _auth.signInWithEmailAndPassword(email: email.trim(), password: password));

  /// Mali veri için Firebase'in 6 karakterinden sıkı: en az 8 karakter, harf ve rakam.
  static String? passwordProblem(String p) =>
      p.length < 8 || !p.contains(RegExp(r'[0-9]')) || !p.contains(RegExp(r'[A-Za-zÇĞİÖŞÜçğıöşü]'))
          ? 'Şifre en az 8 karakter olmalı, harf ve rakam içermeli.'
          : null;

  Future<String?> register(String name, String email, String password) async =>
      passwordProblem(password) ?? await _register(name, email, password);

  Future<String?> _register(String name, String email, String password) => _run(() async {
    final c = await _auth.createUserWithEmailAndPassword(email: email.trim(), password: password);
    await c.user?.updateDisplayName(name.trim());
  });

  Future<String?> resetPassword(String email) => _run(() => _auth.sendPasswordResetEmail(email: email.trim()));

  Future<void> signOut() => _auth.signOut();

  /// Hesap silmeden önce şifreyi yeniden doğrular (Firebase silme için yakın zamanda giriş ister).
  Future<String?> reauthenticate(String password) => _run(() async {
    final u = _auth.currentUser;
    if (u?.email == null) throw FirebaseAuthException(code: 'user-not-found');
    await u!.reauthenticateWithCredential(EmailAuthProvider.credential(email: u.email!, password: password));
  });

  /// Giriş hesabını kalıcı olarak siler.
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
