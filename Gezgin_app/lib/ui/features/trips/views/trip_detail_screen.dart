import 'package:flutter_map/flutter_map.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'dart:io';

import '../../../../data/repositories/note_repository.dart';
import '../../../../data/repositories/photo_repository.dart';
import '../../../../data/repositories/trip_repository.dart';
import '../../../../data/services/share_service.dart';
import '../../../../domain/models/field_note.dart';
import '../../../../domain/models/photo.dart';
import '../../notes/views/note_sheets.dart';
import '../../photos/views/photo_screen.dart';
import '../../../core/format.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/charts.dart';
import '../../../core/widgets/map_parts.dart';
import '../../../core/widgets/stat.dart';
import '../view_models/trip_detail_view_model.dart';

class TripDetailScreen extends StatefulWidget {
  const TripDetailScreen({super.key, required this.tripId});
  final int tripId;

  @override
  State<TripDetailScreen> createState() => _TripDetailScreenState();
}

class _TripDetailScreenState extends State<TripDetailScreen> {
  late final TripDetailViewModel _vm = TripDetailViewModel(
    context.read<TripRepository>(),
    context.read<PhotoRepository>(),
    context.read<NoteRepository>(),
    context.read<ShareService>(),
    widget.tripId,
  )..load();

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  Future<void> _rename() async {
    final controller = TextEditingController(text: _vm.trip!.title);
    final title = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Adını değiştir'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Kaydet'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (title != null) await _vm.rename(title);
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Gezi silinsin mi?'),
        content: const Text(
          'Rota, noktaları, fotoğrafları ve notları kalıcı olarak silinir.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _vm.delete();
    if (mounted) Navigator.pop(context);
  }

  Future<void> _openNote(FieldNote note) async {
    if (await showNoteDetail(context, note) == true) {
      await _vm.deleteNote(note);
    }
  }

  Future<void> _openPhotos(List<Photo> photos, int index) async {
    final deleted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PhotoScreen(photos: photos, initialIndex: index),
      ),
    );
    if (deleted == true) await _vm.reloadPhotos();
  }

  @override
  Widget build(BuildContext context) {
    final p = GezginPalette.of(context);
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        final trip = _vm.trip;
        return Scaffold(
          appBar: AppBar(
            backgroundColor: p.paper,
            title: Text(
              trip?.title ?? '',
              style: TextStyle(fontFamily: AppTheme.serif, color: p.ink),
            ),
            actions: [
              if (trip != null)
                PopupMenuButton<String>(
                  onSelected: (v) => switch (v) {
                    'share' => _vm.shareGpx(),
                    'rename' => _rename(),
                    _ => _delete(),
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'share',
                      child: Text('GPX olarak paylaş'),
                    ),
                    PopupMenuItem(
                      value: 'rename',
                      child: Text('Adını değiştir'),
                    ),
                    PopupMenuItem(value: 'delete', child: Text('Sil')),
                  ],
                ),
            ],
          ),
          body: _vm.loading
              ? const Center(child: CircularProgressIndicator())
              : trip == null
              ? const Center(child: Text('Gezi bulunamadı'))
              : Column(
                  children: [
                    Expanded(
                      child: FlutterMap(
                        options: MapOptions(
                          initialCameraFit: CameraFit.coordinates(
                            coordinates: _vm.route,
                            padding: const EdgeInsets.all(48),
                            maxZoom: 17,
                          ),
                        ),
                        children: [
                          osmTiles(),
                          PolylineLayer(
                            polylines: [trailLine(context, _vm.route)],
                          ),
                          MarkerLayer(
                            markers: [
                              for (final group in groupNearby(_vm.photos))
                                photoMarker(
                                  context,
                                  group,
                                  () => _openPhotos(group, group.length - 1),
                                ),
                              for (final note in _vm.notes)
                                noteMarker(
                                  context,
                                  note.latLng,
                                  () => _openNote(note),
                                ),
                              endpointMarker(
                                context,
                                _vm.route.first,
                                start: true,
                              ),
                              endpointMarker(
                                context,
                                _vm.route.last,
                                start: false,
                              ),
                            ],
                          ),
                          const OsmAttribution(),
                        ],
                      ),
                    ),
                    Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: p.panel,
                        border: Border(top: BorderSide(color: p.line)),
                      ),
                      constraints: BoxConstraints(
                        maxHeight: MediaQuery.sizeOf(context).height * 0.5,
                      ),
                      child: SafeArea(
                        top: false,
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                Fmt.date(trip.startedAt),
                                style: TextStyle(color: p.inkSoft),
                              ),
                              const SizedBox(height: 16),
                              Row(
                                children: [
                                  Expanded(
                                    child: Stat(
                                      label: 'Mesafe',
                                      value: Fmt.distance(trip.distanceM),
                                    ),
                                  ),
                                  Expanded(
                                    child: Stat(
                                      label: 'Süre',
                                      value: Fmt.clock(trip.duration),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              Row(
                                children: [
                                  Expanded(
                                    child: Stat(
                                      label: 'Ort. hız',
                                      value: Fmt.speed(trip.avgSpeedKmh),
                                    ),
                                  ),
                                  Expanded(
                                    child: Stat(
                                      label: 'Saat',
                                      value:
                                          '${DateFormat.Hm().format(trip.startedAt)}'
                                          '–${DateFormat.Hm().format(trip.endedAt!)}',
                                    ),
                                  ),
                                ],
                              ),
                              if (trip.steps != null ||
                                  _vm.profile.isNotEmpty) ...[
                                const SizedBox(height: 16),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Stat(
                                        label: 'Adım',
                                        value: trip.steps == null
                                            ? '—'
                                            : Fmt.count(trip.steps!),
                                      ),
                                    ),
                                    Expanded(
                                      child: Stat(
                                        label: 'Tırmanış',
                                        value: _vm.profile.isEmpty
                                            ? '—'
                                            : '${_vm.climbM.round()} m',
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              if (_vm.profile.isNotEmpty) ...[
                                const SizedBox(height: 24),
                                Text(
                                  'Yükseklik (m)',
                                  style: TextStyle(
                                    fontFamily: AppTheme.serif,
                                    fontSize: 18,
                                    color: p.ink,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                SizedBox(
                                  height: 150,
                                  child: ElevationChart(profile: _vm.profile),
                                ),
                              ],
                              if (_vm.photos.isNotEmpty) ...[
                                const SizedBox(height: 16),
                                SizedBox(
                                  height: 72,
                                  child: ListView.separated(
                                    scrollDirection: Axis.horizontal,
                                    itemCount: _vm.photos.length,
                                    separatorBuilder: (_, _) =>
                                        const SizedBox(width: 8),
                                    itemBuilder: (context, i) => _Thumb(
                                      photo: _vm.photos[i],
                                      onTap: () => _openPhotos(_vm.photos, i),
                                    ),
                                  ),
                                ),
                              ],
                              for (final note in _vm.notes)
                                _NoteTile(
                                  note: note,
                                  onTap: () => _openNote(note),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
        );
      },
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.photo, required this.onTap});
  final Photo photo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.file(
          File(photo.path),
          width: 72,
          height: 72,
          fit: BoxFit.cover,
          cacheWidth: 216,
        ),
      ),
    );
  }
}

class _NoteTile extends StatelessWidget {
  const _NoteTile({required this.note, required this.onTap});
  final FieldNote note;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = GezginPalette.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.edit_note_rounded, size: 20, color: p.trail),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    DateFormat.Hm().format(note.createdAt),
                    style: TextStyle(fontSize: 12, color: p.inkSoft),
                  ),
                  Text(
                    note.text,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: p.ink, height: 1.35),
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
