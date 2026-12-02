import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/services/ar_service.dart';
import '../../../../domain/geometry.dart';
import '../../../../domain/models/room.dart';
import '../../../core/format.dart';
import '../../../core/providers.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/furniture_painter.dart';
import '../../../core/widgets/plan_painter.dart';
import '../../furniture/view_models/furniture_view_model.dart';
import '../../rooms/view_models/rooms_view_model.dart';
import '../../rooms/views/room_dialog.dart';
import 'rect_dialog.dart';

class RoomScreen extends ConsumerWidget {
  const RoomScreen({super.key, required this.id});
  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final room = ref.watch(roomProvider(id));
    return switch (room) {
      AsyncData(:final value?) => _RoomView(value),
      AsyncData() => const Scaffold(
        body: Center(child: Text('Oda bulunamadı')),
      ),
      AsyncError(:final error) => Scaffold(body: Center(child: Text('$error'))),
      _ => const Scaffold(body: Center(child: CircularProgressIndicator())),
    };
  }
}

class _RoomView extends ConsumerWidget {
  const _RoomView(this.room);
  final Room room;

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    final r = await showRoomDialog(
      context,
      title: 'Odayı düzenle',
      initialName: room.name,
      initialCeiling: room.ceilingHeight,
    );
    if (r == null) return;
    await ref
        .read(roomRepositoryProvider)
        .update(room.id, name: r.name, ceilingHeight: r.ceiling);
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('"${room.name}" silinsin mi?'),
        content: const Text('Ölçüler ve plan kalıcı olarak silinir.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(roomRepositoryProvider).delete(room.id);
    if (context.mounted) context.pop();
  }

  Future<void> _manual(BuildContext context, WidgetRef ref) async {
    final r = await showRectDialog(context);
    if (r == null) return;
    await ref
        .read(roomRepositoryProvider)
        .update(
          room.id,
          polygon: [
            const Vec2(0, 0),
            Vec2(r.width, 0),
            Vec2(r.width, r.length),
            Vec2(0, r.length),
          ],
        );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = OdaPalette.of(context);
    final t = Theme.of(context).textTheme;
    final ar = ref.watch(arStatusProvider).value;
    final furniture =
        ref.watch(furnitureListProvider(room.id)).value ?? const [];
    return Scaffold(
      appBar: AppBar(
        title: Text(room.name),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) =>
                v == 'edit' ? _edit(context, ref) : _delete(context, ref),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('Düzenle')),
              PopupMenuItem(value: 'delete', child: Text('Sil')),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: p.card,
                border: Border.all(color: p.grid),
              ),
              child: room.isMeasured
                  ? InkWell(
                      onTap: () => context.push('/room/${room.id}/plan'),
                      child: LayoutBuilder(
                        builder: (context, c) => CustomPaint(
                          size: Size.infinite,
                          painter: PlanPainter(
                            points: room.polygon,
                            transform: PlanTransform.fit(
                              room.polygon,
                              c.biggest,
                            ),
                            palette: p,
                            labelStyle: t.labelMedium!,
                            extra: (canvas, tr) =>
                                paintFurniture(canvas, tr, furniture, p),
                          ),
                        ),
                      ),
                    )
                  : GridPaper(
                      color: p.grid,
                      interval: 80,
                      divisions: 2,
                      subdivisions: 5,
                      child: Center(
                        child: Text(
                          'Plan, ölçümden sonra burada çizilir',
                          style: t.bodyMedium?.copyWith(color: p.inkSoft),
                        ),
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _Stat('ALAN', room.isMeasured ? squareMeters(room.area) : '—'),
              _Stat('ÇEVRE', room.isMeasured ? meters(room.perimeter) : '—'),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _Stat('TAVAN', meters(room.ceilingHeight)),
              _Stat(
                'DUVAR',
                room.isMeasured ? squareMeters(room.wallArea) : '—',
              ),
            ],
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: ar == ArStatus.ready
                ? () => context.push('/room/${room.id}/measure')
                : null,
            icon: const Icon(Icons.view_in_ar),
            label: Text(
              room.isMeasured ? 'Odayı yeniden tara' : 'Odayı kamerayla tara',
            ),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
          ),
          const SizedBox(height: 8),
          if (room.isMeasured) ...[
            FilledButton.icon(
              onPressed: () => context.push('/room/${room.id}/furniture'),
              icon: const Icon(Icons.view_in_ar),
              label: Text(
                furniture.isEmpty
                    ? '3B odada eşya yerleştir'
                    : '3B oda · ${furniture.length} eşya',
              ),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => context.push('/room/${room.id}/plan'),
              icon: const Icon(Icons.architecture),
              label: const Text('Planı düzenle'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
            ),
            const SizedBox(height: 8),
          ],
          OutlinedButton.icon(
            onPressed: () => _manual(context, ref),
            icon: const Icon(Icons.edit_square),
            label: const Text('Ölçüleri elle gir'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final p = OdaPalette.of(context);
    final t = Theme.of(context).textTheme;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: p.dimension, width: 2)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: t.labelSmall?.copyWith(color: p.inkSoft)),
              const SizedBox(height: 2),
              Text(
                value,
                style: t.titleLarge?.copyWith(fontFeatures: AppTheme.figures),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
