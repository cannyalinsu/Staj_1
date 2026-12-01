import 'dart:async';

import 'package:flutter/foundation.dart';

/// Sunucuya ulaşmamış değişikliği olabilen kaynak.
abstract interface class PendingSource implements Listenable {
  int get pendingCount;
}

/// Yazmaları izler. Beklemez: çevrimdışıyken sunucu onayı gelmez ama yazma
/// yerelde hemen görünür.
class WriteTracker {
  WriteTracker({required this.errorText, required this.onChange});

  final String errorText;
  final VoidCallback onChange;

  int _inFlight = 0;

  /// Sunucu onayı bekleyen yazmalar.
  int get inFlight => _inFlight;

  String? _error;

  /// Reddedilen son yazma; yeni bir yazmaya kadar kalır.
  String? get error => _error;

  bool _disposed = false;

  void run(Future<void> work) {
    _inFlight++;
    _error = null;
    work
        .catchError((Object e) {
          debugPrint('Yazma hatası: $e');
          _error = errorText;
        })
        .whenComplete(() {
          _inFlight--;
          if (!_disposed) onChange();
        });
    onChange();
  }

  void dispose() => _disposed = true;
}
