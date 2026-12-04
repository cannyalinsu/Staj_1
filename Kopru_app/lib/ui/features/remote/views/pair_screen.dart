import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/surfaces.dart';
import '../view_models/remote_view_model.dart';
import 'manual_pair_sheet.dart';

/// Okuyucuyu açar; kullanıcı oradan "kodla bağlan"ı seçerse form açılır.
Future<void> openScanner(BuildContext context) async {
  final manual = await context.push<bool>('/pair');
  if (manual == true && context.mounted) await showManualPairSheet(context);
}

/// Bilgisayardaki QR kodu okutma ekranı.
class PairScreen extends ConsumerStatefulWidget {
  const PairScreen({super.key});

  @override
  ConsumerState<PairScreen> createState() => _PairScreenState();
}

class _PairScreenState extends ConsumerState<PairScreen> {
  final _controller = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
  );
  var _done = false;
  String? _rejected;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    for (final b in capture.barcodes) {
      final raw = b.rawValue;
      if (raw == null) continue;
      if (ref.read(remoteViewModelProvider.notifier).pairWithInvite(raw)) {
        _done = true;
        Navigator.pop(context);
        return;
      }
      // Aynı yanlış kod için uyarı bir kez.
      if (raw != _rejected) {
        _rejected = raw;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Bu bir Köprü kodu değil.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
            errorBuilder: (context, error) => _CameraError(error),
          ),
          const IgnorePointer(child: CustomPaint(painter: _FramePainter())),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 24, 28),
              child: Column(
                children: [
                  Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.arrow_back_rounded),
                        color: p.text,
                      ),
                      const SizedBox(width: 4),
                      const SectionLabel('QR kodu okut', size: 15),
                    ],
                  ),
                  const Spacer(),
                  Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: Column(
                      children: [
                        Text(
                          'Bilgisayardaki Köprü penceresinde görünen kodu '
                          'çerçeveye al.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: p.text,
                            fontSize: 16,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 20),
                        SizedBox(
                          width: double.infinity,
                          child: PillButton(
                            label: 'Kodla bağlan',
                            onPressed: () => Navigator.pop(context, true),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CameraError extends StatelessWidget {
  const _CameraError(this.error);
  final MobileScannerException error;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    final denied = error.errorCode == MobileScannerErrorCode.permissionDenied;
    return ColoredBox(
      color: p.bgBottom,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: Text(
            denied
                ? 'Kamera izni verilmedi. Ayarlardan izin verebilir ya da kodla '
                      'bağlanabilirsin.'
                : 'Kamera açılamadı. Kodla bağlanmayı dene.',
            textAlign: TextAlign.center,
            style: TextStyle(color: p.muted, fontSize: 16, height: 1.4),
          ),
        ),
      ),
    );
  }
}

/// Ortada köşeleri belirgin kare; dışı karartılır.
class _FramePainter extends CustomPainter {
  const _FramePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide * 0.68;
    final r = Rect.fromCenter(
      center: size.center(const Offset(0, -30)),
      width: side,
      height: side,
    );
    final hole = RRect.fromRectAndRadius(r, const Radius.circular(28));
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(Offset.zero & size),
        Path()..addRRect(hole),
      ),
      Paint()..color = Colors.black.withValues(alpha: 0.55),
    );
    final corner = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    const len = 34.0, rad = 28.0;
    for (final (x, y, sx, sy) in [
      (r.left, r.top, 1.0, 1.0),
      (r.right, r.top, -1.0, 1.0),
      (r.left, r.bottom, 1.0, -1.0),
      (r.right, r.bottom, -1.0, -1.0),
    ]) {
      canvas.drawPath(
        Path()
          ..moveTo(x, y + sy * (rad + len))
          ..lineTo(x, y + sy * rad)
          ..arcToPoint(
            Offset(x + sx * rad, y),
            radius: const Radius.circular(rad),
            clockwise: sx * sy > 0,
          )
          ..lineTo(x + sx * (rad + len), y),
        corner,
      );
    }
  }

  @override
  bool shouldRepaint(_FramePainter old) => false;
}
