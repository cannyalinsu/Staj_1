import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/services/location_service.dart';
import '../../../core/themes/app_theme.dart';
import '../view_models/map_view_model.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  late final MapViewModel _vm = MapViewModel(LocationService())..start();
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
        builder: (context, vm, _) => Scaffold(
          body: switch (vm.status) {
            MapStatus.ready => _MapBody(controller: _controller),
            MapStatus.loading => const Center(
              child: CircularProgressIndicator(),
            ),
            _ => _Problem(status: vm.status),
          },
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
            onPositionChanged: (_, byGesture) {
              if (byGesture) vm.setFollow(false);
            },
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.murekkep.gezgin',
            ),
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
                Marker(
                  point: pos,
                  width: 22,
                  height: 22,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: p.trail,
                      shape: BoxShape.circle,
                      border: Border.all(color: p.panel, width: 3),
                    ),
                  ),
                ),
              ],
            ),
            SafeArea(
              child: Align(
                alignment: Alignment.bottomLeft,
                child: Container(
                  margin: const EdgeInsets.all(6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  color: p.panel.withValues(alpha: 0.85),
                  child: Text(
                    '© OpenStreetMap katkıda bulunanlar',
                    style: TextStyle(fontSize: 10, color: p.inkSoft),
                  ),
                ),
              ),
            ),
          ],
        ),
        Positioned(
          right: 16,
          bottom: 56,
          child: FloatingActionButton(
            backgroundColor: p.panel,
            foregroundColor: vm.follow ? p.trail : p.ink,
            onPressed: () {
              vm.setFollow(true);
              controller.move(pos, 16);
            },
            child: const Icon(Icons.my_location),
          ),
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
