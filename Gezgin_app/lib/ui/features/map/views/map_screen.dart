import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/repositories/note_repository.dart';
import '../../../../data/repositories/photo_repository.dart';
import '../../../../data/repositories/trip_repository.dart';
import '../../../../data/services/location_service.dart';
import '../../../../data/services/sensor_service.dart';
import '../../../../domain/heading.dart';
import '../../../../domain/models/field_note.dart';
import '../../../../domain/models/photo.dart';
import '../../../core/format.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/map_parts.dart';
import '../../../core/widgets/stat.dart';
import '../../notes/views/note_sheets.dart';
import '../../photos/views/photo_screen.dart';
import '../../trips/views/trip_detail_screen.dart';
import '../../trips/views/trips_screen.dart';
import '../view_models/map_view_model.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  late final MapViewModel _vm = MapViewModel(
    context.read<LocationService>(),
    context.read<TripRepository>(),
    context.read<PhotoRepository>(),
    context.read<NoteRepository>(),
    context.read<SensorService>(),
  )..start();
  final _controller = MapController();

  @override
  void dispose() {
    _vm.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: _vm,
      child: Consumer<MapViewModel>(
        builder: (context, vm, _) => PopScope(
          canPop: !vm.isRecording,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Kayıt sürüyor. Çıkmadan önce geziyi bitir.'),
                ),
              );
            }
          },
          child: Scaffold(
            body: switch (vm.status) {
              MapStatus.ready => _MapBody(controller: _controller),
              MapStatus.loading => const Center(
                child: CircularProgressIndicator(),
              ),
              _ => _Problem(status: vm.status),
            },
          ),
        ),
      ),
    );
  }
}

class _MapBody extends StatelessWidget {
  const _MapBody({required this.controller});
  final MapController controller;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<MapViewModel>();
    final p = GezginPalette.of(context);
    final pos = vm.position!;
    if (vm.follow) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        controller.move(pos, controller.camera.zoom);
      });
    }
    return Stack(
      children: [
        FlutterMap(
          mapController: controller,
          options: MapOptions(
            initialCenter: pos,
            initialZoom: 16,
            // Döndürme kapalı: kuzey hep yukarı, pusula konisi doğru kalır.
            interactionOptions: const InteractionOptions(
              flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
            ),
            onPositionChanged: (_, byGesture) {
              if (byGesture) vm.setFollow(false);
            },
          ),
          children: [
            osmTiles(),
            if (vm.track.length >= 2)
              PolylineLayer(polylines: [trailLine(context, vm.track)]),
            CircleLayer(
              circles: [
                CircleMarker(
                  point: pos,
                  radius: vm.accuracy ?? 10,
                  useRadiusInMeter: true,
                  color: p.trail.withValues(alpha: 0.15),
                  borderColor: p.trail.withValues(alpha: 0.4),
                  borderStrokeWidth: 1,
                ),
              ],
            ),
            MarkerLayer(
              markers: [
                for (final group in groupNearby(vm.photos))
                  photoMarker(
                    context,
                    group,
                    () => _openPhotos(context, group, group.length - 1),
                  ),
                for (final note in vm.notes)
                  noteMarker(
                    context,
                    note.latLng,
                    () => _openNote(context, note),
                  ),
              ],
            ),
            MarkerLayer(
              markers: [
                if (vm.track.isNotEmpty)
                  endpointMarker(context, vm.track.first, start: true),
                Marker(
                  point: pos,
                  width: 64,
                  height: 64,
                  child: IgnorePointer(child: PositionDot(heading: vm.heading)),
                ),
              ],
            ),
          ],
        ),
        SafeArea(
          child: Align(
            alignment: Alignment.topLeft,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: _CompassChip(heading: vm.heading),
            ),
          ),
        ),
        if (!vm.isRecording)
          SafeArea(
            child: Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    backgroundColor: p.panel,
                    foregroundColor: p.ink,
                    side: BorderSide(color: p.line),
                  ),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const TripsScreen()),
                  ),
                  icon: const Icon(Icons.menu_book_outlined, size: 20),
                  label: const Text('Gezilerim'),
                ),
              ),
            ),
          ),
        SafeArea(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  FloatingActionButton.small(
                    heroTag: null,
                    tooltip: 'Not ekle',
                    backgroundColor: p.panel,
                    foregroundColor: p.ink,
                    onPressed: () => _addNote(context),
                    child: const Icon(Icons.edit_note_rounded),
                  ),
                  const SizedBox(height: 8),
                  FloatingActionButton.small(
                    heroTag: null,
                    tooltip: 'Fotoğraf ekle',
                    backgroundColor: p.panel,
                    foregroundColor: p.ink,
                    onPressed: vm.addingPhoto ? null : () => _addPhoto(context),
                    child: vm.addingPhoto
                        ? SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: p.trail,
                            ),
                          )
                        : const Icon(Icons.add_a_photo_outlined),
                  ),
                  const SizedBox(height: 8),
                  FloatingActionButton.small(
                    heroTag: null,
                    tooltip: 'Konumuma dön',
                    backgroundColor: p.panel,
                    foregroundColor: vm.follow ? p.trail : p.ink,
                    onPressed: () {
                      vm.setFollow(true);
                      controller.move(pos, 16);
                    },
                    child: const Icon(Icons.my_location),
                  ),
                  const SizedBox(height: 12),
                  const _RecordPanel(),
                ],
              ),
            ),
          ),
        ),
        const OsmAttribution(),
      ],
    );
  }

  Future<void> _openPhotos(
    BuildContext context,
    List<Photo> photos,
    int index,
  ) async {
    final vm = context.read<MapViewModel>();
    final deleted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PhotoScreen(photos: photos, initialIndex: index),
      ),
    );
    if (deleted == true) await vm.loadPhotos();
  }

  Future<void> _addNote(BuildContext context) async {
    final vm = context.read<MapViewModel>();
    final messenger = ScaffoldMessenger.of(context);
    final text = await showNoteEditor(context);
    if (text == null) return;
    final note = await vm.addNote(text);
    if (note != null) {
      messenger.showSnackBar(const SnackBar(content: Text('Not iğnelendi')));
    }
  }

  Future<void> _openNote(BuildContext context, FieldNote note) async {
    final vm = context.read<MapViewModel>();
    if (await showNoteDetail(context, note) == true) await vm.deleteNote(note);
  }

  Future<void> _addPhoto(BuildContext context) async {
    final vm = context.read<MapViewModel>();
    final messenger = ScaffoldMessenger.of(context);
    final camera = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Fotoğraf çek'),
              onTap: () => Navigator.pop(context, true),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Galeriden seç'),
              subtitle: const Text('Fotoğrafta konum varsa oraya iğnelenir'),
              onTap: () => Navigator.pop(context, false),
            ),
          ],
        ),
      ),
    );
    if (camera == null) return;
    try {
      final photo = await vm.addPhoto(camera: camera);
      if (photo == null) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            photo.labels.isEmpty
                ? 'Fotoğraf iğnelendi'
                : 'İğnelendi · ${photo.labels.take(3).join(', ')}',
          ),
        ),
      );
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Fotoğraf eklenemedi')),
      );
    }
  }
}

class _RecordPanel extends StatelessWidget {
  const _RecordPanel();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<MapViewModel>();
    final p = GezginPalette.of(context);
    if (!vm.isRecording) {
      return SizedBox(
        width: double.infinity,
        height: 56,
        child: FilledButton.icon(
          onPressed: vm.busy ? null : vm.startRecording,
          icon: const Icon(Icons.play_arrow_rounded),
          label: const Text('Gezi başlat', style: TextStyle(fontSize: 16)),
        ),
      );
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      decoration: BoxDecoration(
        color: p.panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.fiber_manual_record, size: 12, color: p.trail),
              const SizedBox(width: 6),
              Text(
                'Kaydediliyor',
                style: TextStyle(color: p.trail, fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: p.ink,
                  foregroundColor: p.paper,
                ),
                onPressed: () => _finish(context, vm),
                icon: const Icon(Icons.stop_rounded),
                label: const Text('Bitir'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(child: _ElapsedStat(since: vm.recordingStartedAt!)),
              Expanded(
                child: Stat(label: 'Mesafe', value: Fmt.distance(vm.distanceM)),
              ),
              Expanded(
                child: Stat(
                  label: 'Adım',
                  value: vm.steps == null ? '—' : Fmt.count(vm.steps!),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _finish(BuildContext context, MapViewModel vm) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    if (!vm.canSave) {
      final end = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Rota çok kısa'),
          content: const Text(
            'Henüz kaydedilecek kadar yol alınmadı. Gezi silinsin mi?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Devam et'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Sil'),
            ),
          ],
        ),
      );
      if (end == true) await vm.discardRecording();
      return;
    }
    final result = await showDialog<_FinishResult>(
      context: context,
      builder: (_) => _FinishDialog(initialTitle: vm.activeTitle!),
    );
    if (result == null) return;
    if (result.title == null) {
      await vm.discardRecording();
      messenger.showSnackBar(const SnackBar(content: Text('Gezi silindi')));
      return;
    }
    final trip = await vm.finishRecording(result.title!);
    if (trip == null) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text('${trip.title} kaydedildi'),
        action: SnackBarAction(
          label: 'Gör',
          onPressed: () => navigator.push(
            MaterialPageRoute(
              builder: (_) => TripDetailScreen(tripId: trip.id),
            ),
          ),
        ),
      ),
    );
  }
}

/// Kendi kendine saniyede bir yenilenen süre (haritayı yeniden çizmeden).
class _ElapsedStat extends StatefulWidget {
  const _ElapsedStat({required this.since});
  final DateTime since;

  @override
  State<_ElapsedStat> createState() => _ElapsedStatState();
}

class _ElapsedStatState extends State<_ElapsedStat> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stat(
    label: 'Süre',
    value: Fmt.clock(DateTime.now().difference(widget.since)),
  );
}

/// title null → sil.
class _FinishResult {
  const _FinishResult(this.title);
  final String? title;
}

class _FinishDialog extends StatefulWidget {
  const _FinishDialog({required this.initialTitle});
  final String initialTitle;

  @override
  State<_FinishDialog> createState() => _FinishDialogState();
}

class _FinishDialogState extends State<_FinishDialog> {
  late final _title = TextEditingController(text: widget.initialTitle);

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Geziyi bitir'),
      content: TextField(
        controller: _title,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(labelText: 'Gezinin adı'),
        onSubmitted: (v) => Navigator.pop(context, _FinishResult(v)),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, const _FinishResult(null)),
          child: const Text('Sil'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Devam et'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _FinishResult(_title.text)),
          child: const Text('Kaydet'),
        ),
      ],
    );
  }
}

class _Problem extends StatelessWidget {
  const _Problem({required this.status});
  final MapStatus status;

  @override
  Widget build(BuildContext context) {
    final p = GezginPalette.of(context);
    final vm = context.read<MapViewModel>();
    final (title, body, action) = switch (status) {
      MapStatus.serviceOff => (
        'Konum kapalı',
        'Haritada yerini göstermek için cihazın konumunu aç.',
        'Konum ayarları',
      ),
      MapStatus.deniedForever => (
        'Konum izni verilmedi',
        'İzni uygulama ayarlarından açman gerekiyor.',
        'Ayarları aç',
      ),
      MapStatus.denied => (
        'Konum izni gerekli',
        'Rotanı çizebilmem için konumuna erişmem lazım.',
        'İzin ver',
      ),
      _ => ('Konum alınamadı', 'Biraz sonra tekrar dene.', 'Tekrar dene'),
    };
    final needsSettings =
        status == MapStatus.serviceOff || status == MapStatus.deniedForever;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.explore_outlined, size: 56, color: p.trail),
            const SizedBox(height: 16),
            Text(
              title,
              style: TextStyle(
                fontFamily: AppTheme.serif,
                fontSize: 24,
                color: p.ink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              body,
              textAlign: TextAlign.center,
              style: TextStyle(color: p.inkSoft),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: needsSettings ? vm.openSettings : vm.start,
              child: Text(action),
            ),
            if (needsSettings)
              TextButton(onPressed: vm.start, child: const Text('Tekrar dene')),
          ],
        ),
      ),
    );
  }
}

/// Sol üstte pusula: kuzeyi gösteren ok + yön (ör. "KD 47°").
class _CompassChip extends StatelessWidget {
  const _CompassChip({required this.heading});
  final ValueListenable<double?> heading;

  @override
  Widget build(BuildContext context) {
    final p = GezginPalette.of(context);
    return ValueListenableBuilder<double?>(
      valueListenable: heading,
      builder: (context, deg, _) {
        if (deg == null) return const SizedBox.shrink();
        return Container(
          padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
          decoration: BoxDecoration(
            color: p.panel,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: p.line),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Ok her zaman gerçek kuzeyi gösterir.
              Transform.rotate(
                angle: -deg * math.pi / 180,
                child: Icon(Icons.navigation_rounded, size: 18, color: p.trail),
              ),
              const SizedBox(width: 6),
              Text(
                '${compassLabel(deg)} ${deg.round()}°',
                style: TextStyle(
                  color: p.ink,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
