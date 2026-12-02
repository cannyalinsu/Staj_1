import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/room.dart';
import '../../../core/format.dart';
import '../../../core/providers.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/room_outline.dart';
import '../view_models/rooms_view_model.dart';
import 'ar_status_card.dart';
import 'room_dialog.dart';

class RoomsScreen extends ConsumerWidget {
  const RoomsScreen({super.key});

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final r = await showRoomDialog(context);
    if (r == null) return;
    final id = await ref
        .read(roomRepositoryProvider)
        .create(r.name, ceilingHeight: r.ceiling);
    if (context.mounted) context.push('/room/$id');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rooms = ref.watch(roomsProvider);
    final p = OdaPalette.of(context);
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ODA PLANI',
                      style: t.labelSmall?.copyWith(color: p.inkSoft),
                    ),
                    const SizedBox(height: 4),
                    Text('Odalarım', style: t.headlineMedium),
                    if (rooms.value case final list? when list.isNotEmpty)
                      Text(
                        '${list.length} oda · toplam '
                        '${squareMeters(list.fold(0.0, (s, r) => s + r.area))}',
                        style: t.bodyMedium?.copyWith(
                          color: p.inkSoft,
                          fontFeatures: AppTheme.figures,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SliverToBoxAdapter(child: ArStatusCard()),
            switch (rooms) {
              AsyncData(:final value) when value.isEmpty =>
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: _Empty(),
                ),
              AsyncData(:final value) => SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                sliver: SliverGrid.builder(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 0.82,
                  ),
                  itemCount: value.length,
                  itemBuilder: (_, i) => _RoomTile(value[i]),
                ),
              ),
              AsyncError(:final error) => SliverFillRemaining(
                child: Center(child: Text('Odalar yüklenemedi: $error')),
              ),
              _ => const SliverFillRemaining(
                child: Center(child: CircularProgressIndicator()),
              ),
            },
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _add(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Oda ekle'),
      ),
    );
  }
}

class _RoomTile extends StatelessWidget {
  const _RoomTile(this.room);
  final Room room;

  @override
  Widget build(BuildContext context) {
    final p = OdaPalette.of(context);
    final t = Theme.of(context).textTheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/room/${room.id}'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: GridPaper(
                color: p.grid.withValues(alpha: 0.6),
                interval: 40,
                divisions: 1,
                subdivisions: 4,
                child: room.isMeasured
                    ? Padding(
                        padding: const EdgeInsets.all(14),
                        child: RoomOutline(polygon: room.polygon),
                      )
                    : Center(
                        child: Icon(
                          Icons.straighten,
                          color: p.inkSoft,
                          size: 28,
                        ),
                      ),
              ),
            ),
            Divider(height: 1, color: p.grid),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    room.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    room.isMeasured ? squareMeters(room.area) : 'Ölçülmedi',
                    style: t.bodySmall?.copyWith(
                      color: p.inkSoft,
                      fontFeatures: AppTheme.figures,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final p = OdaPalette.of(context);
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 0, 32, 96),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.square_foot, size: 56, color: p.tape),
          const SizedBox(height: 12),
          Text('Henüz oda yok', style: t.titleLarge),
          const SizedBox(height: 6),
          Text(
            'Bir oda ekle, kamerayla tara; odanın 3B kopyası ve '
            'içindeki eşyalar kendiliğinden çıksın.',
            textAlign: TextAlign.center,
            style: t.bodyMedium?.copyWith(color: p.inkSoft),
          ),
        ],
      ),
    );
  }
}
