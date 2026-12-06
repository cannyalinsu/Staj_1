import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Firebase'i ve App Check'i açar. App Check konsolda zorunlu kılınınca istekler yalnız gerçek
/// uygulamadan (Play Integrity) kabul edilir; açık API anahtarıyla dışarıdan toplu yazma yapılamaz.
/// Hata ayıklama sürümü ve cihaz testleri hata ayıklama sağlayıcısını kullanır: logcat'te çıkan
/// "debug secret" konsolda App Check > Uygulamalar > Hata ayıklama jetonlarına eklenmeli.
Future<void> initCloud() async {
  if (kIsWeb) return _initWeb();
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

/// Web paneli: Firebase konsolunda projeye web uygulaması eklenince verilen değerler derlemede verilir:
/// `flutter build web --dart-define=FIREBASE_WEB_APP_ID=... --dart-define=FIREBASE_WEB_API_KEY=...`
/// Verilmezse bulut açılmaz, panel örnek verilerle çalışır. Değerler gizli değildir (tarayıcıda görünür);
/// erişimi Firestore kuralları ve giriş korur. Yayın adresi Authentication > Yetkili alan adlarına eklenmeli.
/// App Check web'de reCAPTCHA anahtarı ister; zorunlu kılınmadan önce eklenmeli.
Future<void> _initWeb() async {
  const appId = String.fromEnvironment('FIREBASE_WEB_APP_ID');
  const apiKey = String.fromEnvironment('FIREBASE_WEB_API_KEY');
  if (appId.isEmpty || apiKey.isEmpty) throw StateError('web için Firebase ayarı verilmedi');
  await Firebase.initializeApp(
    options: const FirebaseOptions(
      apiKey: apiKey,
      appId: appId,
      messagingSenderId: '608205701663',
      projectId: 'mizan-staj-2026',
      authDomain: 'mizan-staj-2026.firebaseapp.com',
      storageBucket: 'mizan-staj-2026.firebasestorage.app',
    ),
  );
}
