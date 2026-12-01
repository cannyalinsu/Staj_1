import 'package:flutter/foundation.dart';

import '../../../../data/repositories/home_repository.dart';
import '../../../../domain/invite_code.dart';
import '../../../../domain/models/app_user.dart';

enum SetupAction { create, join }

class HomeSetupViewModel extends ChangeNotifier {
  HomeSetupViewModel({required this._homes, required this._user});

  static const maxName = 30;

  final HomeRepository _homes;
  final AppUser _user;
  bool _disposed = false;

  SetupAction? _busy;
  SetupAction? get busy => _busy;

  String? _createError;
  String? get createError => _createError;

  String? _joinError;
  String? get joinError => _joinError;

  Future<void> create(String name) async {
    if (_busy != null) return;
    final clean = name.trim();
    if (clean.isEmpty) {
      _createError = 'Evine bir ad ver.';
      notifyListeners();
      return;
    }
    await _run(SetupAction.create, () => _homes.createHome(_user, clean));
  }

  Future<void> join(String input) async {
    if (_busy != null) return;
    final code = InviteCode.parse(input);
    if (code == null) {
      _joinError = 'Kod ${InviteCode.length} karakter olmalı.';
      notifyListeners();
      return;
    }
    await _run(SetupAction.join, () => _homes.joinHome(_user, code));
  }

  Future<void> _run(SetupAction action, Future<void> Function() work) async {
    _busy = action;
    _createError = _joinError = null;
    notifyListeners();
    String? error;
    try {
      await work();
    } on InviteNotFound {
      error = 'Bu kodla bir ev bulunamadı.';
    } catch (e) {
      debugPrint('Ev hatası: $e');
      error = 'Olmadı. İnternetini kontrol edip tekrar dene.';
    }
    _busy = null;
    if (action == SetupAction.create) {
      _createError = error;
    } else {
      _joinError = error;
    }
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
