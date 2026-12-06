import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Firebase'i ve App Check'i açar. App Check konsolda zorunlu kılınınca istekler yalnız gerçek
/// uygulamadan (Play Integrity) kabul edilir; açık API anahtarıyla dışarıdan toplu yazma yapılamaz.
/// Hata ayıklama sürümü ve cihaz testleri hata ayıklama sağlayıcısını kullanır: logcat'te çıkan
/// "debug secret" konsolda App Check > Uygulamalar > Hata ayıklama jetonlarına eklenmeli.
Future<void> initCloud() async {
  await Firebase.initializeApp();
  try {
    await FirebaseAppCheck.instance.activate(
      providerAndroid: kReleaseMode ? const AndroidPlayIntegrityProvider() : const AndroidDebugProvider(),
    );
  } catch (e) {
    // Zorunlu değilken App Check'in açılamaması bulutu durdurmasın.
    debugPrint('app check: $e');
  }
}
