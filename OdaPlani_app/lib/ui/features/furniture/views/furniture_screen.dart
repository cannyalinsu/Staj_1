import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/fit.dart';
import '../../../../domain/geometry.dart';
import '../../../../domain/models/furniture.dart';
import '../../../../domain/models/room.dart';
import '../../../../domain/scene3d.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/furniture_painter.dart';
import '../../../core/widgets/room_3d_painter.dart';
import '../../rooms/view_models/rooms_view_model.dart';
import '../view_models/furniture_view_model.dart';
import 'furniture_catalog.dart';

/// Odanın serbest 3B görünümü: döndür, yakınlaştır, eşyaları taşı ve düzenle.
class FurnitureScreen extends ConsumerWidget {
  const FurnitureScreen({super.key, required this.roomId});
  final int roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final room = ref.watch(roomProvider(roomId)).value;
    final items = ref.watch(furnitureListProvider(roomId)).value;
    if (room == null || items == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final editor = ref.watch(furnitureViewModelProvider(roomId));
    // Sürüklenen mobilya veritabanına yazılana kadar anlık konumuyla gösterilir.
    final shown = [
      for (final f in items)
        if (editor.dragging?.id == f.id) editor.dragging! else f,
    ];
    final invalid = invalidFurniture(room.polygon, shown);
    final selected = shown.where((f) => f.id == editor.selected).firstOrNull;
    final guesses = shown.where((f) => f.detected).length;
    final t = Theme.of(context).textTheme;
    final p = OdaPalette.of(context);
    final used = (occupiedRatio(room.polygon, shown) * 100).round();

    return Scaffold(
      appBar: AppBar(title: Text('${room.name} · 3B')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Row(
              children: [
                Text(
                  'Zemin %$used dolu',
                  style: t.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontFeatures: AppTheme.figures,
                  ),
                ),
                const Spacer(),
                if (invalid.isNotEmpty)
                  Text(
                    '${invalid.length} mobilya sığmıyor',
                    style: t.bodyMedium?.copyWith(
                      color: p.dimension,
                      fontWeight: FontWeight.w600,
                    ),
                  )
                else if (guesses > 0)
                  Text(
                    '$guesses tahmini eşya',
                    style: t.bodyMedium?.copyWith(color: p.inkSoft),
                  ),
              ],
            ),
          ),
          Expanded(
            child: _Viewport(
              room: room,
              items: shown,
              invalid: invalid,
              selected: editor.selected,
            ),
          ),
          if (selected != null)
            _SelectionBar(roomId: roomId, item: selected)
          else
            _AddBar(roomId: roomId, room: room, items: items),
        ],
      ),
    );
  }
}

enum _Gesture { none, orbit, drag, pinch }

class _Viewport extends ConsumerStatefulWidget {
  const _Viewport({
    required this.room,
    required this.items,
    required this.invalid,
    required this.selected,
  });

  final Room room;
  final List<Furniture> items;
  final Set<int> invalid;
  final int? selected;

  @override
  ConsumerState<_Viewport> createState() => _ViewportState();
}

class _ViewportState extends ConsumerState<_Viewport> {
  late OrbitCamera _camera = _home();
  _Gesture _gesture = _Gesture.none;

  // Sürükleme: başlangıçtaki mobilya ve tutulan noktanın merkeze uzaklığı.
  Furniture? _dragStart;
  Vec2 _grab = const Vec2(0, 0);

  // İki parmak: başlangıç kamerası ve hareket.
  late OrbitCamera _pinchCamera;
  double _pinchScale = 1, _pinchRotation = 0;

  Size _size = Size.zero;

  FurnitureViewModel get _vm =>
      ref.read(furnitureViewModelProvider(widget.room.id).notifier);

  OrbitCamera _home() =>
      OrbitCamera.fit(widget.room.polygon, widget.room.ceilingHeight);

  Furniture? _pick(Offset o) =>
      pickFurniture(_camera.ray(o, _size), widget.items);

  Vec2? _floor(Offset o) => _camera.ray(o, _size).hitFloor()?.plan;

  void _onStart(ScaleStartDetails d) {
    if (d.pointerCount >= 2) {
      _beginPinch(d.localFocalPoint);
      return;
    }
    final f = _pick(d.localFocalPoint);
    final hit = _floor(d.localFocalPoint);
    if (f != null && hit != null) {
      _gesture = _Gesture.drag;
      _dragStart = f;
      _grab = Vec2(hit.x - f.x, hit.y - f.y);
      _vm.dragStart(f);
    } else {
      _gesture = _Gesture.orbit;
    }
  }

  void _beginPinch(Offset focal) {
    if (_gesture == _Gesture.drag) _endDrag();
    _gesture = _Gesture.pinch;
    _pinchCamera = _camera;
    _pinchScale = 1;
    _pinchRotation = 0;
  }

  void _onUpdate(ScaleUpdateDetails d) {
    if (d.pointerCount >= 2 && _gesture != _Gesture.pinch) {
      _beginPinch(d.localFocalPoint);
      _pinchScale = d.scale;
      _pinchRotation = d.rotation;
    }
    switch (_gesture) {
      case _Gesture.orbit:
        setState(() {
          _camera = _camera.copyWith(
            yaw: _camera.yaw - d.focalPointDelta.dx * 0.008,
            pitch: _camera.pitch + d.focalPointDelta.dy * 0.006,
          );
        });
      case _Gesture.pinch:
        // İki parmakla: yakınlaştır, çevir, kaydır.
        final c = _camera, base = _pinchCamera;
        final fwd = Vec3(c.forward.x, 0, c.forward.z).normalized;
        final k = c.distance * 0.0016;
        setState(() {
          _camera = c.copyWith(
            distance: base.distance * _pinchScale / d.scale.clamp(0.2, 5),
            yaw: base.yaw - (d.rotation - _pinchRotation),
            target:
                c.target -
                c.right * (d.focalPointDelta.dx * k) +
                fwd * (d.focalPointDelta.dy * k),
          );
        });
      case _Gesture.drag:
        final f = _dragStart, hit = _floor(d.localFocalPoint);
        if (f == null || hit == null) return;
        _vm.dragTo(f, Vec2(hit.x - _grab.x, hit.y - _grab.y));
      case _Gesture.none:
    }
  }

  void _endDrag() {
    _dragStart = null;
    _vm.dragEnd();
  }

  void _onEnd(ScaleEndDetails d) {
    if (_gesture == _Gesture.drag) _endDrag();
    _gesture = _Gesture.none;
  }

  @override
  Widget build(BuildContext context) {
    final p = OdaPalette.of(context);
    return Stack(
      children: [
        Positioned.fill(
          child: LayoutBuilder(
            builder: (context, c) {
              _size = c.biggest;
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) => _vm.select(_pick(d.localPosition)?.id),
                onScaleStart: _onStart,
                onScaleUpdate: _onUpdate,
                onScaleEnd: _onEnd,
                child: CustomPaint(
                  size: Size.infinite,
                  painter: Room3dPainter(
                    room: widget.room.polygon,
                    ceiling: widget.room.ceilingHeight,
                    items: widget.items,
                    camera: _camera,
                    palette: p,
                    selected: widget.selected,
                    invalid: widget.invalid,
                  ),
                ),
              );
            },
          ),
        ),
        Positioned(
          right: 12,
          top: 4,
          child: Column(
            children: [
              IconButton.filledTonal(
                tooltip: 'Yukarıdan bak',
                onPressed: () => setState(
                  () => _camera = _home().copyWith(
                    pitch: OrbitCamera.maxPitch,
                    yaw: 0,
                  ),
                ),
                icon: const Icon(Icons.grid_view),
              ),
              const SizedBox(height: 8),
              IconButton.filledTonal(
                tooltip: 'Görünümü sıfırla',
                onPressed: () => setState(() => _camera = _home()),
                icon: const Icon(Icons.threed_rotation),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AddBar extends ConsumerWidget {
  const _AddBar({
    required this.roomId,
    required this.room,
    required this.items,
  });
  final int roomId;
  final Room room;
  final List<Furniture> items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final p = OdaPalette.of(context);
    return _BottomPanel(
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Döndürmek için kaydır, yakınlaştırmak için iki parmak. '
              'Eşyayı tutup sürükle.',
              style: t.bodySmall?.copyWith(color: p.inkSoft),
            ),
          ),
          const SizedBox(width: 12),
          FilledButton.icon(
            onPressed: () async {
              final kind = await showFurnitureCatalog(context);
              if (kind == null) return;
              final r = await ref
                  .read(furnitureViewModelProvider(roomId).notifier)
                  .add(kind, room.polygon, items);
              if (!context.mounted) return;
              final msg = switch (r) {
                AddResult.noRoom =>
                  '${kind.label} bu odada boş bir yere sığmıyor',
                AddResult.rotated => '${kind.label} sığması için döndürüldü',
                AddResult.placed => null,
              };
              if (msg != null) {
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(SnackBar(content: Text(msg)));
              }
            },
            icon: const Icon(Icons.add),
            label: const Text('Ekle'),
          ),
        ],
      ),
    );
  }
}

class _SelectionBar extends ConsumerWidget {
  const _SelectionBar({required this.roomId, required this.item});
  final int roomId;
  final Furniture item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vm = ref.read(furnitureViewModelProvider(roomId).notifier);
    final t = Theme.of(context).textTheme;
    final p = OdaPalette.of(context);
    String cm(double m) => (m * 100).round().toString();
    const step = math.pi / 12;
    return _BottomPanel(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(furnitureIcon(item.kind), color: p.ink),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      item.detected ? '${item.name} (tahmini)' : item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${cm(item.width)} × ${cm(item.depth)} × '
                      '${cm(item.height)} cm · '
                      '${(item.angle * 180 / math.pi).round()}°',
                      style: t.bodySmall?.copyWith(
                        color: p.inkSoft,
                        fontFeatures: AppTheme.figures,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Bitti',
                onPressed: () => vm.select(null),
                icon: const Icon(Icons.check),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              _Action(
                icon: Icons.rotate_left,
                label: '15°',
                onTap: () => vm.rotate(item, -step),
              ),
              _Action(
                icon: Icons.rotate_right,
                label: '15°',
                onTap: () => vm.rotate(item, step),
              ),
              _Action(
                icon: Icons.straighten,
                label: 'Boyut',
                onTap: () async {
                  final s = await showSizeDialog(context, item);
                  if (s != null) {
                    await vm.resize(item, s.width, s.depth, s.height);
                  }
                },
              ),
              _Action(
                icon: Icons.swap_horiz,
                label: 'Değiştir',
                onTap: () async {
                  final kind = await showFurnitureCatalog(context);
                  if (kind != null) await vm.changeKind(item, kind);
                },
              ),
              _Action(
                icon: Icons.delete_outline,
                label: 'Sil',
                onTap: () => vm.delete(item),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 22),
              const SizedBox(height: 2),
              Text(label, style: t.labelSmall),
            ],
          ),
        ),
      ),
    );
  }
}

class _BottomPanel extends StatelessWidget {
  const _BottomPanel({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = OdaPalette.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.card,
        border: Border(top: BorderSide(color: p.grid)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}
