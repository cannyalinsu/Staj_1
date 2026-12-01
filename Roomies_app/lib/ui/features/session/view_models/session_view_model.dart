import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../data/repositories/auth_repository.dart';
import '../../../../data/repositories/home_repository.dart';
import '../../../../domain/models/app_user.dart';
import '../../../../domain/models/home.dart';

enum SessionStage { loading, signedOut, noHome, home, error }

/// Hangi ekranın açılacağını belirler: giriş → ev kurma → ev.
class SessionViewModel extends ChangeNotifier {
  SessionViewModel({required this._auth, required this._homes}) {
    _userSub = _auth.watchUser().listen(_onUser, onError: (_) => _fail());
  }

  final AuthRepository _auth;
  final HomeRepository _homes;
  late final StreamSubscription<AppUser?> _userSub;
  StreamSubscription<Home?>? _homeSub;
  Timer? _slow;

  /// Çevrimdışıyken önbellekte ev yoksa sonsuza dek beklenmez.
  static const loadTimeout = Duration(seconds: 12);

  SessionStage _stage = SessionStage.loading;
  SessionStage get stage => _stage;

  AppUser? _user;
  AppUser? get user => _user;

  Home? _home;
  Home? get home => _home;

  void _onUser(AppUser? user) {
    _slow?.cancel();
    _homeSub?.cancel();
    _homeSub = null;
    _user = user;
    _home = null;
    if (user == null) {
      _set(SessionStage.signedOut);
    } else {
      _listenHome(user);
    }
  }

  void _listenHome(AppUser user) {
    _set(SessionStage.loading);
    _slow = Timer(loadTimeout, () {
      if (_stage == SessionStage.loading) _fail();
    });
    _homeSub = _homes.watchHome(user.id).listen((home) {
      _slow?.cancel();
      _home = home;
      _set(home == null ? SessionStage.noHome : SessionStage.home);
    }, onError: (_) => _fail());
  }

  void _fail() => _set(SessionStage.error);

  void _set(SessionStage stage) {
    _stage = stage;
    notifyListeners();
  }

  void retry() => _onUser(_user);

  Future<void> signOut() => _auth.signOut();

  /// Başarılıysa `true`; yeni durum akıştan gelir.
  Future<bool> leaveHome() async {
    final user = _user;
    final home = _home;
    if (user == null || home == null) return false;
    try {
      await _homes.leaveHome(user, home);
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    _slow?.cancel();
    _userSub.cancel();
    _homeSub?.cancel();
    super.dispose();
  }
}
