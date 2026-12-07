import 'dart:ui';

import 'package:flutter/foundation.dart' show kReleaseMode;

import 'package:material_ui/material_ui.dart';

/// Kısa bildirimlerin (SnackBar) gösterildiği yer; MaterialApp'e verilir.
final messengerKey = GlobalKey<ScaffoldMessengerState>();

/// Uygulama genelinde hata yönetimi; main()'de runApp'ten önce çağrılır.
/// - [userMessage] hatayı kullanıcıya gösterilecek metne çevirebiliyorsa (ör. sunucunun reddettiği işlem)
///   ekranın altında kısa bildirim olarak gösterilir, hata sayılmaz.
/// - Yakalanmayan tüm hatalar [report]'a gelir (ileride hata izleme servisi buraya bağlanır;
///   oraya kişisel veri gitmemeli).
/// - Canlıda çöken bir ekran parçası iç ayrıntı göstermeden Türkçe mesaj gösterir.
/// - Canlıda debugPrint susar: hata metinlerinde belge, vergi no gibi veriler logcat'e düşmez.
void installErrorHandlers({
  bool release = kReleaseMode,
  void Function(Object error, StackTrace stack)? report,
  String? Function(Object error)? userMessage,
}) {
  void send(Object e, StackTrace s) {
    if (userMessage?.call(e) case final message?) {
      messengerKey.currentState?.showSnackBar(SnackBar(content: Text(message)));
      return;
    }
    if (report != null) {
      report(e, s);
    } else if (!release) {
      debugPrint('hata: $e\n$s');
    }
  }

  FlutterError.onError = (d) {
    if (!release) FlutterError.presentError(d);
    send(d.exception, d.stack ?? StackTrace.empty);
  };
  PlatformDispatcher.instance.onError = (e, s) {
    send(e, s);
    return true;
  };
  if (release) {
    ErrorWidget.builder = (_) => const AppErrorView();
    debugPrint = (String? message, {int? wrapWidth}) {};
  }
}

/// Çöken ekran parçasının yerine geçen sade mesaj.
class AppErrorView extends StatelessWidget {
  const AppErrorView({super.key});

  @override
  Widget build(BuildContext context) => const Material(
    type: MaterialType.transparency,
    child: Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'Bu bölüm açılamadı. Uygulamayı kapatıp yeniden açmayı dene; sorun sürerse bize bildir.',
          textAlign: TextAlign.center,
        ),
      ),
    ),
  );
}
