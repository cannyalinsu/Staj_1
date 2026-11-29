// Play Store görsellerini üretir: 512 px ikon ve üç dilde 1024×500
// tanıtım görseli. Uygulamanın kendi fontları ve bileşenleriyle çizilir.
//
//   flutter test tool/store_art_test.dart
//
// Çıktı: store/graphics/
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:subtrack/l10n/app_strings.dart';
import 'package:subtrack/ui/core/themes/app_theme.dart';
import 'package:subtrack/ui/core/widgets/brutal.dart';
import 'package:subtrack/utils/money.dart';

const _lime = Color(0xFFC6F432);
const _ink = Color(0xFF111111);

Future<void> _loadFont(String family, String file) async {
  final bytes = File('assets/fonts/$file').readAsBytesSync();
  final loader = FontLoader(family)
    ..addFont(Future.value(ByteData.sublistView(bytes)));
  await loader.load();
}

Future<void> _render(
  WidgetTester tester,
  Size size,
  Widget child,
  String out, {
  Locale locale = const Locale('en'),
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  final key = GlobalKey();
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: locale,
      supportedLocales: AppStrings.supportedLocales,
      localizationsDelegates: [
        AppStrings.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      theme: AppTheme.light,
      home: RepaintBoundary(
        key: key,
        child: Material(type: MaterialType.transparency, child: child),
      ),
    ),
  );
  await tester.pumpAndSettle();
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File(out)
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(() async {
    await _loadFont(AppTheme.sans, 'SpaceGrotesk.ttf');
    await _loadFont(AppTheme.mono, 'JetBrainsMono.ttf');
    // Test ortamında sistem fontu yok: ₺ gibi eksik karakterler için yedek.
    final fallback = FontLoader('Roboto')
      ..addFont(
        Future.value(
          ByteData.sublistView(
            File('C:/Windows/Fonts/segoeui.ttf').readAsBytesSync(),
          ),
        ),
      );
    await fallback.load();
  });

  testWidgets('ikon 512', (tester) async {
    await _render(
      tester,
      const Size(512, 512),
      CustomPaint(size: const Size(512, 512), painter: _IconPainter()),
      'store/graphics/icon_512.png',
    );
  });

  for (final lang in _Lang.all) {
    testWidgets('tanıtım görseli ${lang.code}', (tester) async {
      await _render(
        tester,
        const Size(1024, 500),
        _Feature(lang),
        'store/graphics/feature_${lang.code}.png',
        locale: Locale(lang.locale),
      );
    });
  }
}

/// Adaptif ikonun (res/drawable/ic_launcher_*.xml) aynısı; 108'lik
/// görünümün ortadaki 80 birimi 512 px'e yayılır.
class _IconPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = _lime);
    final k = size.width / 80;
    canvas
      ..scale(k)
      ..translate(-14, -14);
    Path receipt() {
      final p = Path()
        ..moveTo(35, 26)
        ..lineTo(71, 26)
        ..lineTo(71, 74);
      for (var i = 0; i < 6; i++) {
        p
          ..relativeLineTo(-3, 3.5)
          ..relativeLineTo(-3, -3.5);
      }
      return p..close();
    }

    canvas
      ..drawPath(receipt().shift(const Offset(4, 4)), Paint()..color = _ink)
      ..drawPath(receipt(), Paint()..color = Colors.white)
      ..drawPath(
        receipt(),
        Paint()
          ..color = _ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeJoin = StrokeJoin.miter,
      );
    const bars = [
      (41.0, 32.0, 16.0, 4.5),
      (41.0, 41.5, 12.0, 2.5),
      (59.0, 41.5, 6.0, 2.5),
      (41.0, 47.0, 9.0, 2.5),
      (60.0, 47.0, 5.0, 2.5),
      (41.0, 53.0, 3.0, 1.5),
      (46.25, 53.0, 3.0, 1.5),
      (51.5, 53.0, 3.0, 1.5),
      (56.75, 53.0, 3.0, 1.5),
      (62.0, 53.0, 3.0, 1.5),
      (41.0, 59.0, 8.0, 3.0),
      (53.0, 58.0, 12.0, 5.0),
      (41.0, 66.0, 1.5, 5.0),
      (44.0, 66.0, 1.0, 5.0),
      (46.5, 66.0, 2.0, 5.0),
      (50.0, 66.0, 1.0, 5.0),
      (52.5, 66.0, 1.5, 5.0),
      (55.5, 66.0, 1.0, 5.0),
      (58.0, 66.0, 2.0, 5.0),
      (61.5, 66.0, 1.0, 5.0),
      (63.5, 66.0, 1.5, 5.0),
    ];
    final ink = Paint()..color = _ink;
    for (final (x, y, w, h) in bars) {
      canvas.drawRect(Rect.fromLTWH(x, y, w, h), ink);
    }
  }

  @override
  bool shouldRepaint(_IconPainter oldDelegate) => false;
}

class _Lang {
  const _Lang(
    this.code,
    this.locale,
    this.currency,
    this.headline,
    this.tagline,
    this.receiptTitle,
    this.rows,
    this.total,
    this.stamp,
  );

  final String code;
  final String locale;
  final String currency;
  final String headline;
  final String tagline;
  final String receiptTitle;
  final List<(String, int)> rows;
  final String total;
  final String stamp;

  static const all = [
    _Lang(
      'tr',
      'tr',
      'TRY',
      'Unutulan\naboneliği yakala.',
      'DENETLE · İPTAL ET · BİRİKTİR',
      'TASARRUF FİŞİ',
      [('Disney+', 179988), ('Amazon Prime', 83880), ('Spor salonu', 1800000)],
      'YILDA',
      'İPTAL',
    ),
    _Lang(
      'en',
      'en',
      'EUR',
      'Catch the\nforgotten ones.',
      'AUDIT · CANCEL · SAVE',
      'SAVINGS RECEIPT',
      [('Disney+', 11988), ('Amazon Prime', 10788), ('Gym', 47880)],
      'PER YEAR',
      'CANCELLED',
    ),
    _Lang(
      'de',
      'de',
      'EUR',
      'Vergessene\nAbos aufspüren.',
      'PRÜFEN · KÜNDIGEN · SPAREN',
      'SPAR-BELEG',
      [('Disney+', 11988), ('Amazon Prime', 10788), ('Fitnessstudio', 47880)],
      'PRO JAHR',
      'GEKÜNDIGT',
    ),
  ];
}

class _Feature extends StatelessWidget {
  const _Feature(this.lang);

  final _Lang lang;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    String money(int minor) => formatMoney(minor, lang.currency, lang.locale);
    final total = lang.rows.fold(0, (sum, r) => sum + r.$2);
    return ColoredBox(
      color: _lime,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(64, 0, 72, 0),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Wordmark(size: 30),
                  const SizedBox(height: 28),
                  Text(
                    lang.headline,
                    style: AppTheme.weight(
                      text.displayMedium!.copyWith(
                        color: _ink,
                        fontSize: 54,
                        height: 1.02,
                        letterSpacing: -1.5,
                      ),
                      FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    lang.tagline,
                    style: AppTheme.monoStyle(context, size: 18, color: _ink),
                  ),
                ],
              ),
            ),
            Transform.rotate(
              angle: -0.05,
              child: SizedBox(
                width: 340,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    ReceiptPaper(
                      padding: const EdgeInsets.fromLTRB(22, 26, 22, 22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          MonoLabel(lang.receiptTitle, size: 14),
                          const DashedLine(),
                          for (final (name, amount) in lang.rows)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: LeaderRow(
                                left: name,
                                right: money(amount),
                              ),
                            ),
                          const DashedLine(),
                          LeaderRow(
                            left: lang.total,
                            right: money(total),
                            bold: true,
                          ),
                          const SizedBox(height: 16),
                          const Barcode(height: 40),
                        ],
                      ),
                    ),
                    Positioned(
                      right: 14,
                      bottom: 22,
                      child: Transform.rotate(
                        angle: -0.2,
                        child: Stamp(lang.stamp, size: 20),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
