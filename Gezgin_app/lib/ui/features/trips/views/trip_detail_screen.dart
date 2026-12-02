import 'package:flutter_map/flutter_map.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/repositories/trip_repository.dart';
import '../../../core/format.dart';
import '../../../core/themes/app_theme.dart';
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
        content: const Text('Rota ve tüm noktaları kalıcı olarak silinir.'),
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
                  onSelected: (v) => v == 'rename' ? _rename() : _delete(),
                  itemBuilder: (_) => const [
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
                      child: SafeArea(
                        top: false,
                        child: Padding(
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
