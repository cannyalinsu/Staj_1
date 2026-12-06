import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/ui/core/error_handling.dart';

/// Testler genel işleyicileri değiştirir; her test sonunda eskilerine döner.
Future<void> withHandlers(Future<void> Function() body) async {
  final flutter = FlutterError.onError, platform = PlatformDispatcher.instance.onError;
  final widget = ErrorWidget.builder, print = debugPrint;
  try {
    await body();
  } finally {
    FlutterError.onError = flutter;
    PlatformDispatcher.instance.onError = platform;
    ErrorWidget.builder = widget;
    debugPrint = print;
  }
}

void main() {
  testWidgets('canlıda çöken ekran yerine Türkçe mesaj, iç ayrıntı yok', (t) async {
    await withHandlers(() async {
      installErrorHandlers(release: true);
      await t.pumpWidget(MaterialApp(home: Builder(builder: (_) => throw StateError('users tablosu: 10000000146'))));
      t.takeException();
      expect(find.textContaining('açılamadı'), findsOneWidget);
      expect(find.textContaining('10000000146'), findsNothing);
    });
  });

  testWidgets('yakalanmayan hatalar tek noktaya gelir', (t) async {
    await withHandlers(() async {
      final got = <Object>[];
      installErrorHandlers(release: true, report: (e, _) => got.add(e));
      expect(PlatformDispatcher.instance.onError?.call(StateError('a'), StackTrace.empty), isTrue);
      FlutterError.onError?.call(FlutterErrorDetails(exception: StateError('b')));
      expect(got.map((e) => '$e'), ['Bad state: a', 'Bad state: b']);
    });
  });

  testWidgets('canlıda debugPrint susar (log ile kişisel veri sızmaz)', (t) async {
    await withHandlers(() async {
      final before = debugPrint;
      installErrorHandlers(release: true);
      expect(identical(debugPrint, before), isFalse);
    });
  });
}
