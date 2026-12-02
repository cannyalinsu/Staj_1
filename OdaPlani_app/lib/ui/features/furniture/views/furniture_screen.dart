import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/fit.dart';
import '../../../../domain/geometry.dart';
import '../../../../domain/models/furniture.dart';
import '../../../../domain/models/room.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/furniture_painter.dart';
import '../../../core/widgets/plan_painter.dart';
import '../../rooms/view_models/rooms_view_model.dart';
import '../view_models/furniture_view_model.dart';
import 'furniture_catalog.dart';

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
    final t = Theme.of(context).textTheme;
    final p = OdaPalette.of(context);
    final used = (occupiedRatio(room.polygon, shown) * 100).round();

    return Scaffold(
      appBar: AppBar(title: Text('${room.name} · Mobilya')),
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
                  ),
              ],
            ),
          ),
          Expanded(
            child: _Board(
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

class _Board extends ConsumerStatefulWidget {
  const _Board({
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
  ConsumerState<_Board> createState() => _BoardState();
}

class _BoardState extends ConsumerState<_Board> {
  Furniture? _dragStart;
  Offset? _panOrigin;

  FurnitureViewModel get _vm =>
      ref.read(furnitureViewModelProvider(widget.room.id).notifier);

  /// Dokunulan mobilya: önce seçili, sonra halı olmayanlar, en son halılar.
  Furniture? _hit(PlanTransform t, Offset o) {
    final p = t.toWorld(o);
    bool inside(Furniture f) {
      final r = f.rect;
      return p.x >= r.minX && p.x <= r.maxX && p.y >= r.minY && p.y <= r.maxY;
    }

    final hits = widget.items.where(inside).toList()
      ..sort((a, b) {
        int rank(Furniture f) =>
            f.id == widget.selected ? 0 : (f.kind.overlaps ? 2 : 1);
        return rank(a).compareTo(rank(b));
      });
    return hits.firstOrNull;
  }

  @override
  Widget build(BuildContext context) {
    final p = OdaPalette.of(context);
    return LayoutBuilder(
      builder: (context, c) {
        final t = PlanTransform.fit(widget.room.polygon, c.biggest);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) => _vm.select(_hit(t, d.localPosition)?.id),
          onPanStart: (d) {
            final f = _hit(t, d.localPosition);
            if (f == null) return;
            _dragStart = f;
            _panOrigin = d.localPosition;
            _vm.dragStart(f);
          },
          onPanUpdate: (d) {
            final f = _dragStart, o = _panOrigin;
            if (f == null || o == null) return;
            final delta = (d.localPosition - o) / t.scale;
            _vm.dragUpdate(f, Vec2(delta.dx, delta.dy));
          },
          onPanEnd: (_) {
            if (_dragStart == null) return;
            _dragStart = null;
            _vm.dragEnd();
          },
          child: CustomPaint(
            size: Size.infinite,
            painter: PlanPainter(
              points: widget.room.polygon,
              transform: t,
              palette: p,
              labelStyle: Theme.of(context).textTheme.labelMedium!,
              extra: (canvas, t) => paintFurniture(
                canvas,
                t,
                widget.items,
                p,
                selected: widget.selected,
                invalid: widget.invalid,
              ),
            ),
          ),
        );
      },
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
    return _BottomPanel(
      child: FilledButton.icon(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
        onPressed: () async {
          final kind = await showFurnitureCatalog(context);
          if (kind == null) return;
          final r = await ref
              .read(furnitureViewModelProvider(roomId).notifier)
              .add(kind, room.polygon, items);
          if (!context.mounted) return;
          final msg = switch (r) {
            AddResult.noRoom => '${kind.label} bu odada boş bir yere sığmıyor',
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
        label: const Text('Mobilya ekle'),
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
    return _BottomPanel(
      child: Row(
        children: [
          Icon(furnitureIcon(item.kind), color: p.ink),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
                Text(
                  '${cm(item.width)} × ${cm(item.depth)} cm',
                  style: t.bodySmall?.copyWith(
                    color: p.inkSoft,
                    fontFeatures: AppTheme.figures,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Döndür',
            onPressed: () => vm.rotate(item),
            icon: const Icon(Icons.rotate_90_degrees_cw_outlined),
          ),
          IconButton(
            tooltip: 'Boyut',
            onPressed: () async {
              final s = await showSizeDialog(context, item);
              if (s != null) await vm.resize(item, s.width, s.depth);
            },
            icon: const Icon(Icons.straighten),
          ),
          IconButton(
            tooltip: 'Sil',
            onPressed: () => vm.delete(item),
            icon: const Icon(Icons.delete_outline),
          ),
          IconButton(
            tooltip: 'Bitti',
            onPressed: () => vm.select(null),
            icon: const Icon(Icons.check),
          ),
        ],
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
          child: SizedBox(height: 52, child: Center(child: child)),
        ),
      ),
    );
  }
}
