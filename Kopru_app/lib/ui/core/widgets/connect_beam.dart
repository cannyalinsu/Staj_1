import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../themes/app_theme.dart';

enum BeamState { searching, connected, failed }

/// İmza anı: solda telefon, sağda bilgisayar, arada çizgi. Ararken çizgide
/// bir ışık gezer; bağlanınca çizgi iki uçtan ortaya dolar ve ortada
/// parlayan onay çıkar.
class ConnectBeam extends StatefulWidget {
  const ConnectBeam({super.key, required this.state, this.height = 190});

  final BeamState state;
  final double height;

  @override
  State<ConnectBeam> createState() => _ConnectBeamState();
}

class _ConnectBeamState extends State<ConnectBeam>
    with TickerProviderStateMixin {
  /// Arama ışığı (sürekli döner).
  late final _scan = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  /// Bağlanma / hata geçişi (bir kez).
  late final _settle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );

  @override
  void initState() {
    super.initState();
    _apply(animate: false);
  }

  @override
  void didUpdateWidget(ConnectBeam old) {
    super.didUpdateWidget(old);
    if (old.state != widget.state) _apply(animate: true);
  }

  void _apply({required bool animate}) {
    final reduce = WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations;
    if (widget.state == BeamState.searching) {
      _settle.value = 0;
      if (!reduce) _scan.repeat();
    } else {
      _scan.stop();
      if (animate && !reduce) {
        _settle.forward(from: 0);
      } else {
        _settle.value = 1;
      }
    }
  }

  @override
  void dispose() {
    _scan.dispose();
    _settle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    return SizedBox(
      height: widget.height,
      width: double.infinity,
      child: AnimatedBuilder(
        animation: Listenable.merge([_scan, _settle]),
        builder: (context, _) => CustomPaint(
          painter: _BeamPainter(
            state: widget.state,
            scan: _scan.value,
            settle: _settle.value,
            p: p,
          ),
        ),
      ),
    );
  }
}

class _BeamPainter extends CustomPainter {
  _BeamPainter({
    required this.state,
    required this.scan,
    required this.settle,
    required this.p,
  });

  final BeamState state;
  final double scan;
  final double settle;
  final KopruPalette p;

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height;
    final cy = h / 2;
    final phone = Rect.fromCenter(
      center: Offset(h * 0.2, cy),
      width: h * 0.4,
      height: h * 0.72,
    );
    final monitor = Rect.fromLTWH(
      size.width - h * 0.66,
      cy - h * 0.26,
      h * 0.66,
      h * 0.42,
    );
    _phone(canvas, phone);
    _monitor(canvas, monitor);

    final a = Offset(phone.right + h * 0.09, cy);
    final b = Offset(monitor.left - h * 0.09, cy);
    final mid = Offset((a.dx + b.dx) / 2, cy);
    final r = h * 0.11;

    final accent = switch (state) {
      BeamState.connected => p.live,
      BeamState.failed => p.danger,
      BeamState.searching => p.steel,
    };
    final line = Paint()
      ..strokeWidth = h * 0.022
      ..strokeCap = StrokeCap.round;

    // Sönük temel çizgi.
    canvas.drawLine(a, b, line..color = p.track);

    if (state == BeamState.searching) {
      // Gezen ışık: soldan sağa, kuyruğu solan.
      final x = a.dx + (b.dx - a.dx) * Curves.easeInOut.transform(scan);
      final tail = (b.dx - a.dx) * 0.22;
      canvas.drawLine(
        Offset(math.max(a.dx, x - tail), cy),
        Offset(x, cy),
        line
          ..shader = LinearGradient(
            colors: [accent.withValues(alpha: 0), accent],
          ).createShader(Rect.fromLTRB(x - tail, cy - 2, x, cy + 2)),
      );
      line.shader = null;
      _node(canvas, a, h, p.faint);
      _node(canvas, b, h, p.faint);
      canvas.drawCircle(
        mid,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = h * 0.016
          ..color = p.faint,
      );
      return;
    }

    // Çizgi iki uçtan ortaya dolar (0..0.45), sonra daire açılır.
    final grow = Curves.easeOutCubic.transform((settle / 0.45).clamp(0, 1));
    line.color = accent;
    canvas.drawLine(a, Offset.lerp(a, mid, grow)!, line);
    canvas.drawLine(b, Offset.lerp(b, mid, grow)!, line);
    _node(canvas, a, h, accent);
    _node(canvas, b, h, accent);

    final pop = ((settle - 0.4) / 0.6).clamp(0.0, 1.0);
    if (pop <= 0) return;
    final scale = Curves.elasticOut.transform(pop);
    final glow = 0.55 + 0.45 * math.sin(pop * math.pi);
    canvas.drawCircle(
      mid,
      r * 1.75 * scale,
      Paint()
        ..color = accent.withValues(alpha: 0.28 * glow)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, h * 0.06),
    );
    canvas.drawCircle(
      mid,
      r * 1.45 * scale,
      Paint()..color = accent.withValues(alpha: 0.35),
    );
    canvas.drawCircle(mid, r * scale, Paint()..color = accent);

    final mark = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.028
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final s = r * 0.5 * scale;
    if (state == BeamState.connected) {
      canvas.drawPath(
        Path()
          ..moveTo(mid.dx - s, mid.dy)
          ..lineTo(mid.dx - s * 0.25, mid.dy + s * 0.7)
          ..lineTo(mid.dx + s, mid.dy - s * 0.6),
        mark,
      );
    } else {
      canvas.drawLine(
        mid + Offset(-s, -s) * 0.8,
        mid + Offset(s, s) * 0.8,
        mark,
      );
      canvas.drawLine(
        mid + Offset(s, -s) * 0.8,
        mid + Offset(-s, s) * 0.8,
        mark,
      );
    }
  }

  void _node(Canvas canvas, Offset c, double h, Color color) {
    canvas.drawCircle(c, h * 0.045, Paint()..color = p.bgBottom);
    canvas.drawCircle(c, h * 0.034, Paint()..color = color);
  }

  void _phone(Canvas canvas, Rect r) {
    final rr = RRect.fromRectAndRadius(r, Radius.circular(r.width * 0.2));
    canvas.drawRRect(
      rr,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.black, p.bgBottom],
        ).createShader(r),
    );
    canvas.drawRRect(
      rr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = p.muted.withValues(alpha: 0.5),
    );
    _glyph(canvas, r.center, r.width * 0.42);
  }

  void _monitor(Canvas canvas, Rect r) {
    final rr = RRect.fromRectAndRadius(r, Radius.circular(r.height * 0.1));
    canvas.drawRRect(rr, Paint()..color = Colors.black);
    canvas.drawRRect(
      rr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = p.muted.withValues(alpha: 0.5),
    );
    final stand = Paint()
      ..color = p.muted.withValues(alpha: 0.5)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    final foot = r.bottom + r.height * 0.32;
    canvas.drawLine(
      Offset(r.center.dx, r.bottom),
      Offset(r.center.dx, foot),
      stand,
    );
    canvas.drawLine(
      Offset(r.center.dx - r.width * 0.18, foot),
      Offset(r.center.dx + r.width * 0.18, foot),
      stand,
    );
    _glyph(canvas, r.center, r.height * 0.42);
  }

  /// Cihaz ekranındaki küçük köprü kemeri.
  void _glyph(Canvas canvas, Offset c, double s) {
    final paint = Paint()
      ..color = p.text
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.12
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(
      Path()
        ..moveTo(c.dx - s / 2, c.dy + s * 0.25)
        ..quadraticBezierTo(
          c.dx,
          c.dy - s * 0.55,
          c.dx + s / 2,
          c.dy + s * 0.25,
        ),
      paint,
    );
  }

  @override
  bool shouldRepaint(_BeamPainter old) =>
      old.scan != scan || old.settle != settle || old.state != state;
}
