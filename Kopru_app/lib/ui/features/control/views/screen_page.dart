import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/surfaces.dart';
import '../view_models/screen_view_model.dart';

Future<void> openScreenPage(BuildContext context) =>
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const ScreenPage()));

/// Bilgisayar ekranı tam ekran. Dokun: tıkla · çift dokun: çift tıkla ·
/// uzun bas: sağ tık · tek parmakla sürükle: sürükle-bırak · iki parmakla
/// kaydır: sayfa kaydır · iki parmakla aç/kıs: yakınlaştır.
class ScreenPage extends ConsumerStatefulWidget {
  const ScreenPage({super.key});

  @override
  ConsumerState<ScreenPage> createState() => _ScreenPageState();
}

enum _Two { undecided, zoom, scroll }

class _ScreenPageState extends ConsumerState<ScreenPage> {
  late final ScreenViewModel _vm = ref.read(screenViewModelProvider.notifier);

  // Görünüm dönüşümü: ölçek ve kaydırma (yalnız telefonda).
  double _scale = 1;
  Offset _offset = Offset.zero;

  // Hareket durumu.
  var _dragging = false;
  var _two = _Two.undecided;
  double _baseScale = 1;
  Offset _doubleAt = Offset.zero;
  Size _box = Size.zero;

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  void _start() {
    final v = View.of(context);
    final px = v.physicalSize;
    _vm.start(maxWidth: math.max(px.width, px.height).round());
  }

  @override
  void dispose() {
    _vm.stop();
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  /// Görüntünün kutudaki yeri (sığdırılmış, ölçeksiz).
  Rect _imageRect(double aspect) {
    final box = _box;
    if (box.isEmpty) return Rect.zero;
    final w = math.min(box.width, box.height * aspect);
    final h = w / aspect;
    return Rect.fromLTWH((box.width - w) / 2, (box.height - h) / 2, w, h);
  }

  /// Ekrandaki noktadan bilgisayar ekranında 0..1 konuma; dışındaysa null.
  Offset? _toScreen(Offset local) {
    final r = _imageRect(ref.read(screenViewModelProvider).aspect);
    if (r.isEmpty) return null;
    final scene = (local - _offset) / _scale;
    final x = (scene.dx - r.left) / r.width;
    final y = (scene.dy - r.top) / r.height;
    if (x < 0 || x > 1 || y < 0 || y > 1) return null;
    return Offset(x, y);
  }

  void _clampOffset() {
    final b = _box;
    _offset = Offset(
      _offset.dx.clamp(b.width - b.width * _scale, 0),
      _offset.dy.clamp(b.height - b.height * _scale, 0),
    );
  }

  void _onScaleStart(ScaleStartDetails d) {
    _two = _Two.undecided;
    _baseScale = _scale;
    if (d.pointerCount == 1) {
      final at = _toScreen(d.localFocalPoint);
      if (at != null) {
        _dragging = true;
        _vm.dragStart(at);
      }
    }
  }

  void _onScaleUpdate(ScaleUpdateDetails d) {
    if (d.pointerCount == 1) {
      if (!_dragging) return;
      final at = _toScreen(d.localFocalPoint);
      if (at != null) _vm.dragTo(at);
      return;
    }
    // İkinci parmak geldi: süren sürükleme bırakılır.
    if (_dragging) {
      _dragging = false;
      _vm.dragEnd();
      _baseScale = _scale;
    }
    if (_two == _Two.undecided) {
      if ((d.scale - 1).abs() > 0.08) {
        _two = _Two.zoom;
      } else if (d.focalPointDelta.distance > 0) {
        _two = _scale > 1.01 ? _Two.zoom : _Two.scroll;
      }
    }
    switch (_two) {
      case _Two.zoom:
        final next = (_baseScale * d.scale).clamp(1.0, 5.0);
        final focal = d.localFocalPoint;
        setState(() {
          _offset = focal - (focal - _offset) * (next / _scale);
          _offset += d.focalPointDelta;
          _scale = next;
          _clampOffset();
        });
      case _Two.scroll:
        _vm.scroll(d.focalPointDelta);
      case _Two.undecided:
    }
  }

  void _onScaleEnd(ScaleEndDetails d) {
    if (_dragging) {
      _dragging = false;
      _vm.dragEnd();
    }
    _two = _Two.undecided;
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(screenViewModelProvider);
    final p = KopruPalette.of(context);
    final frame = s.frame;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(
            child: LayoutBuilder(
              builder: (context, c) {
                _box = c.biggest;
                final r = _imageRect(s.aspect);
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  supportedDevices: const {
                    PointerDeviceKind.touch,
                    PointerDeviceKind.stylus,
                  },
                  onTapUp: (d) {
                    final at = _toScreen(d.localPosition);
                    if (at != null) _vm.tap(at);
                  },
                  onDoubleTapDown: (d) => _doubleAt = d.localPosition,
                  onDoubleTap: () {
                    final at = _toScreen(_doubleAt);
                    if (at != null) _vm.doubleTap(at);
                  },
                  onLongPressStart: (d) {
                    final at = _toScreen(d.localPosition);
                    if (at != null) _vm.rightClick(at);
                  },
                  onScaleStart: _onScaleStart,
                  onScaleUpdate: _onScaleUpdate,
                  onScaleEnd: _onScaleEnd,
                  child: ClipRect(
                    child: Transform(
                      transform: Matrix4.identity()
                        ..translateByDouble(_offset.dx, _offset.dy, 0, 1)
                        ..scaleByDouble(_scale, _scale, 1, 1),
                      child: Stack(
                        children: [
                          if (frame != null)
                            Positioned.fromRect(
                              rect: r,
                              child: Image.memory(
                                frame,
                                gaplessPlayback: true,
                                fit: BoxFit.fill,
                                filterQuality: FilterQuality.medium,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          if (s.phase != ScreenPhase.live) Center(child: _Status(s)),
          Positioned(
            top: 12,
            right: 12,
            child: SafeArea(
              child: Row(
                children: [
                  if (s.phase == ScreenPhase.live)
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: StatusPill(text: '${s.fps} fps', color: p.live),
                    ),
                  _CloseButton(onTap: () => Navigator.of(context).pop()),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Status extends ConsumerWidget {
  const _Status(this.s);
  final ScreenViewState s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = KopruPalette.of(context);
    final stopped = s.phase == ScreenPhase.stopped;
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Panel(
        padding: const EdgeInsets.all(26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SectionLabel(
              stopped ? 'Ekran kapandı' : 'Bilgisayarda izin bekleniyor',
              size: 13,
              color: stopped ? p.danger : p.muted,
            ),
            const SizedBox(height: 12),
            Text(
              stopped
                  ? s.message ?? ''
                  : 'Bilgisayarda Köprü\'de "İzin ver"e bas.',
              textAlign: TextAlign.center,
              style: TextStyle(color: p.muted, fontSize: 15, height: 1.4),
            ),
            if (stopped) ...[
              const SizedBox(height: 20),
              PillButton(
                label: 'Yeniden dene',
                solid: true,
                onPressed: () {
                  final px = View.of(context).physicalSize;
                  ref
                      .read(screenViewModelProvider.notifier)
                      .start(maxWidth: math.max(px.width, px.height).round());
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CloseButton extends StatelessWidget {
  const _CloseButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    return Material(
      color: p.panelHigh.withValues(alpha: 0.85),
      shape: CircleBorder(side: BorderSide(color: p.stroke)),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Icon(Icons.close_rounded, color: p.text, size: 22),
        ),
      ),
    );
  }
}
