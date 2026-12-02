import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/repositories/trip_repository.dart';
import '../../../../domain/models/trip.dart';
import '../../../core/format.dart';
import '../../../core/themes/app_theme.dart';
import '../view_models/trips_view_model.dart';
import '../../stats/views/stats_screen.dart';
import 'trip_detail_screen.dart';

class TripsScreen extends StatefulWidget {
  const TripsScreen({super.key});

  @override
  State<TripsScreen> createState() => _TripsScreenState();
}

class _TripsScreenState extends State<TripsScreen> {
  late final TripsViewModel _vm = TripsViewModel(context.read<TripRepository>())
    ..load();

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  Future<void> _open(Trip trip) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => TripDetailScreen(tripId: trip.id)),
    );
    _vm.load();
  }

  @override
  Widget build(BuildContext context) {
    final p = GezginPalette.of(context);
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          backgroundColor: p.paper,
          title: Text(
            'Gezilerim',
            style: TextStyle(fontFamily: AppTheme.serif, color: p.ink),
          ),
          actions: [
            IconButton(
              tooltip: 'İstatistik',
              onPressed: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const StatsScreen())),
              icon: const Icon(Icons.insights_rounded),
            ),
          ],
        ),
        body: _vm.loading
            ? const Center(child: CircularProgressIndicator())
            : _vm.trips.isEmpty
            ? const _Empty()
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12, left: 4),
                    child: Text(
                      '${_vm.trips.length} gezi · '
                      '${Fmt.distance(_vm.totalDistanceM)} yol',
                      style: TextStyle(color: p.inkSoft),
                    ),
                  ),
                  for (final t in _vm.trips)
                    _TripTile(trip: t, onTap: () => _open(t)),
                ],
              ),
      ),
    );
  }
}

class _TripTile extends StatelessWidget {
  const _TripTile({required this.trip, required this.onTap});
  final Trip trip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = GezginPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: p.panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: p.line),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(Icons.route_outlined, color: p.trail),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        trip.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AppTheme.serif,
                          fontSize: 18,
                          color: p.ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${Fmt.distance(trip.distanceM)} · '
                        '${Fmt.duration(trip.duration)}',
                        style: TextStyle(color: p.inkSoft),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: p.inkSoft),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final p = GezginPalette.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.hiking, size: 56, color: p.trail),
            const SizedBox(height: 16),
            Text(
              'Henüz gezi yok',
              style: TextStyle(
                fontFamily: AppTheme.serif,
                fontSize: 22,
                color: p.ink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Haritada "Gezi başlat"a bas, yürüdüğün yol buraya kaydedilsin.',
              textAlign: TextAlign.center,
              style: TextStyle(color: p.inkSoft),
            ),
          ],
        ),
      ),
    );
  }
}
