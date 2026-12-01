import 'package:flutter/foundation.dart';

import '../../../../data/repositories/auth_repository.dart';

class SignInViewModel extends ChangeNotifier {
  SignInViewModel({required this._auth});

  final AuthRepository _auth;
  bool _disposed = false;

  bool _busy = false;
  bool get busy => _busy;

  String? _error;
  String? get error => _error;

  Future<void> signIn() async {
    if (_busy) return;
    _busy = true;
    _error = null;
    notifyListeners();
    try {
      await _auth.signInWithGoogle();
    } catch (e) {
      debugPrint('Giriş hatası: $e');
      _error = 'Giriş yapılamadı. İnternetini kontrol edip tekrar dene.';
    }
    _busy = false;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
