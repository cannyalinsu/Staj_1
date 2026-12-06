import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

/// Zorunlu güncelleme. Bulutta `config/app` belgesindeki `minBuild` (pubspec'teki +sayı) bu sürümden
/// büyükse uygulama kullanılmadan önce güncelleme ister. Bozuk sürüm çıkarsa geri alma yolu budur:
/// düzeltilmiş sürüm yayınlanır, minBuild artırılır. Belgeyi yalnız konsoldan yazılır (kurallar yazmaya kapalı).
bool mustUpdate(int build, Object? minBuild) => minBuild is int && build < minBuild;

/// Bağlantı yoksa ya da okunamazsa false: güncelleme denetimi uygulamayı kilitlemez.
Future<bool> checkUpdate(int build, {FirebaseFirestore? db}) async {
  try {
    final s = await (db ?? FirebaseFirestore.instance).doc('config/app').get().timeout(const Duration(seconds: 5));
    return mustUpdate(build, s.data()?['minBuild']);
  } catch (e) {
    debugPrint('güncelleme denetimi: $e');
    return false;
  }
}
