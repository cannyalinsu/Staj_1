import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../domain/heat_field.dart';
import '../../../domain/models/plan.dart';
import '../themes/app_theme.dart';

/// Planı (odalar, ısı katmanı, modem, ölçüm noktaları) çizer ve dokunuşları
/// metre cinsinden bildirir.
class PlanView extends StatefulWidget {
  const PlanView({
    super.key,
    required this.plan,
    this.field,
    this.showGrid = false,
    this.showSamples = true,
    this.draft,
    this.selected,
    this.pending,
    this.pendingProgress = 0,
    this.spot,
    this.onTap,
    this.onPanStart,
    this.onPanUpdate,
    this.onPanEnd,
  });

  final Plan plan;
  final HeatField? field;
  final bool showGrid;
  final bool showSamples;
  final Rect? draft;
  final Room? selected;
  final Offset? pending;
  final double pendingProgress;
  final Offset? spot;
  final ValueChanged<Offset>? onTap;
  final ValueChanged<Offset>? onPanStart;
  final ValueChanged<Offset>? onPanUpdate;
  final VoidCallback? onPanEnd;

  @override
  State<PlanView> createState() => _PlanViewState();
}

class _PlanViewState extends State<PlanView> {
  static const _pad = 18.0;
  ui.Image? _heat;
  HeatField? _heatFor;
  Color? _heatTone;

  @override
  void dispose() {
    _heat?.dispose();
    super.dispose();
  }

  void _ensureHeat(CekimPalette p) {
    final f = widget.field;
    if (identical(f, _heatFor) && _heatTone == p.excellent) return;
    _heatFor = f;
    _heatTone = p.excellent;
    if (f == null || f.isEmpty) {
      _heat?.dispose();
      _heat = null;
      return;
    }
    final px = Uint8List(f.cols * f.rows * 4);
    for (var i = 0; i < f.values.length; i++) {
      final c = p.heat(f.values[i]);
      px[i * 4] = (c.r * 255).round();
      px[i * 4 + 1] = (c.g * 255).round();
      px[i * 4 + 2] = (c.b * 255).round();
      px[i * 4 + 3] = 255;
    }
    ui.decodeImageFromPixels(
      px,
      f.cols,
      f.rows,
      ui.PixelFormat.rgba8888,
      (img) {
        if (!mounted || !identical(_heatFor, f)) {
          img.dispose();
          return;
        }
        setState(() {
          _heat?.dispose();
          _heat = img;
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = CekimPalette.of(context);
    _ensureHeat(p);
    final plan = widget.plan;
    return LayoutBuilder(
      builder: (context, c) {
        final scale = (c.maxWidth - _pad * 2) / plan.width;
        final height = plan.height * scale + _pad * 2;
        Offset toM(Offset local) => Offset(
          ((local.dx - _pad) / scale).clamp(0, plan.width),
          ((local.dy - _pad) / scale).clamp(0, plan.height),
        );
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: widget.onTap == null ? null : (d) => widget.onTap!(toM(d.localPosition)),
          onPanStart: widget.onPanStart == null ? null : (d) => widget.onPanStart!(toM(d.localPosition)),
          onPanUpdate: widget.onPanUpdate == null ? null : (d) => widget.onPanUpdate!(toM(d.localPosition)),
          onPanEnd: widget.onPanEnd == null ? null : (_) => widget.onPanEnd!(),
          child: SizedBox(
            width: c.maxWidth,
            height: height,
            child: CustomPaint(
              painter: _PlanPainter(
                plan: plan,
                palette: p,
                heat: widget.field == null ? null : _heat,
                scale: scale,
                pad: _pad,
                showGrid: widget.showGrid,
                showSamples: widget.showSamples,
                draft: widget.draft,
                selected: widget.selected,
                pending: widget.pending,
                pendingProgress: widget.pendingProgress,
                spot: widget.spot,
                textScale: MediaQuery.textScalerOf(context),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _PlanPainter extends CustomPainter {
  _PlanPainter({
    required this.plan,
    required this.palette,
    required this.heat,
    required this.scale,
    required this.pad,
    required this.showGrid,
    required this.showSamples,
    required this.draft,
    required this.selected,
    required this.pending,
    required this.pendingProgress,
    required this.spot,
    required this.textScale,
  });

  final Plan plan;
  final CekimPalette palette;
  final ui.Image? heat;
  final double scale;
  final double pad;
  final bool showGrid;
  final bool showSamples;
  final Rect? draft;
  final Room? selected;
  final Offset? pending;
  final double pendingProgress;
  final Offset? spot;
  final TextScaler textScale;

  Offset _pt(double x, double y) => Offset(pad + x * scale, pad + y * scale);
  Rect _rect(Room r) => Rect.fromLTWH(pad + r.x * scale, pad + r.y * scale, r.w * scale, r.h * scale);

  @override
  void paint(Canvas canvas, Size size) {
    final p = palette;
    canvas.drawRect(Offset.zero & size, Paint()..color = p.field);

    if (showGrid) {
      final dot = Paint()..color = p.wall.withValues(alpha: 0.55);
      for (var x = 0; x <= plan.width; x++) {
        for (var y = 0; y <= plan.height; y++) {
          canvas.drawCircle(_pt(x.toDouble(), y.toDouble()), 1.6, dot);
        }
      }
    }

    // Odalar: zemin, ısı, duvar.
    final rooms = Path();
    for (final r in plan.rooms) {
      rooms.addRRect(RRect.fromRectAndRadius(_rect(r), const Radius.circular(3)));
    }
    canvas.drawPath(rooms, Paint()..color = p.room);
    if (heat != null) {
      canvas.save();
      canvas.clipPath(rooms);
      paintImage(
        canvas: canvas,
        rect: Rect.fromLTWH(pad, pad, plan.width * scale, plan.height * scale),
        image: heat!,
        fit: BoxFit.fill,
        filterQuality: FilterQuality.medium,
        opacity: 0.82,
      );
      canvas.restore();
    }
    final wall = Paint()
      ..color = p.wall
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    for (final r in plan.rooms) {
      canvas.drawRRect(RRect.fromRectAndRadius(_rect(r), const Radius.circular(3)), wall);
    }
    if (selected != null) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(_rect(selected!), const Radius.circular(3)),
        Paint()
          ..color = p.accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5,
      );
    }
    for (final r in plan.rooms) {
      _label(canvas, r.name, _rect(r), corner: true);
    }

    if (showSamples) {
      final fill = Paint()..color = Colors.white;
      final ring = Paint()
        ..color = p.ink.withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5;
      for (final s in plan.samples) {
        final c = _pt(s.x, s.y);
        canvas.drawCircle(c, 4, fill);
        canvas.drawCircle(c, 4, ring);
      }
    }

    if (spot != null) {
      final c = _pt(spot!.dx, spot!.dy);
      canvas.drawCircle(c, 22, Paint()..color = p.accent.withValues(alpha: 0.18));
      _badge(canvas, c, Icons.wifi_tethering_rounded, p.accent);
    }

    if (plan.hasRouter) {
      _badge(canvas, _pt(plan.routerX!, plan.routerY!), Icons.router_outlined, p.ink);
    }

    if (draft != null) {
      final r = Rect.fromLTRB(
        pad + draft!.left * scale,
        pad + draft!.top * scale,
        pad + draft!.right * scale,
        pad + draft!.bottom * scale,
      );
      canvas.drawRect(r, Paint()..color = p.accent.withValues(alpha: 0.12));
      canvas.drawRect(
        r,
        Paint()
          ..color = p.accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );
      _label(canvas, '${_m(draft!.width)} × ${_m(draft!.height)} m', r, color: p.accent);
    }

    if (pending != null) {
      final c = _pt(pending!.dx, pending!.dy);
      canvas.drawCircle(c, 18, Paint()..color = p.accent.withValues(alpha: 0.16));
      canvas.drawCircle(c, 6, Paint()..color = p.accent);
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: 18),
        -math.pi / 2,
        math.pi * 2 * pendingProgress,
        false,
        Paint()
          ..color = p.accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  String _m(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1).replaceAll('.', ',');

  /// [corner] ise sol üst köşeye, değilse ortaya yazar (işaretlerle çakışmasın).
  void _label(Canvas canvas, String text, Rect r, {Color? color, bool corner = false}) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: AppTheme.font,
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: color ?? palette.ink,
          shadows: [Shadow(color: palette.room, blurRadius: 4)],
        ),
      ),
      textAlign: corner ? TextAlign.left : TextAlign.center,
      textDirection: TextDirection.ltr,
      textScaler: textScale.clamp(maxScaleFactor: 1.3),
      maxLines: 2,
      ellipsis: '…',
    )..layout(maxWidth: math.max(0, r.width - 12));
    if (tp.height > r.height - 8) return;
    tp.paint(canvas, corner ? r.topLeft + const Offset(7, 5) : r.center - Offset(tp.width / 2, tp.height / 2));
  }

  void _badge(Canvas canvas, Offset c, IconData icon, Color color) {
    canvas.drawCircle(c + const Offset(0, 2), 15, Paint()..color = palette.wall);
    canvas.drawCircle(c, 15, Paint()..color = palette.bg);
    canvas.drawCircle(
      c,
      15,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    final tp = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(fontFamily: icon.fontFamily, package: icon.fontPackage, fontSize: 18, color: color),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(_PlanPainter old) => true;
}
