import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../domain/models/app_user.dart';

abstract interface class AuthRepository {
  Stream<AppUser?> watchUser();

  /// Kullanıcı vazgeçerse `false` döner.
  Future<bool> signInWithGoogle();

  Future<void> signOut();
}

class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository({FirebaseAuth? auth})
    : _auth = auth ?? FirebaseAuth.instance;

  final FirebaseAuth _auth;
  Future<void>? _googleReady;

  @override
  Stream<AppUser?> watchUser() => _auth.authStateChanges().map((user) {
    if (user == null) return null;
    final name = user.displayName?.trim() ?? '';
    return AppUser(id: user.uid, name: name.isEmpty ? 'İsimsiz' : name);
  });

  @override
  Future<bool> signInWithGoogle() async {
    await _initGoogle();
    try {
      final account = await GoogleSignIn.instance.authenticate();
      await _auth.signInWithCredential(
        GoogleAuthProvider.credential(idToken: account.authentication.idToken),
      );
      return true;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return false;
      rethrow;
    }
  }

  @override
  Future<void> signOut() async {
    await _initGoogle();
    await GoogleSignIn.instance.signOut();
    await _auth.signOut();
  }

  Future<void> _initGoogle() =>
      _googleReady ??= GoogleSignIn.instance.initialize();
}
