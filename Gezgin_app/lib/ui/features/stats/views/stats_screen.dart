import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/repositories/note_repository.dart';
import '../../../../data/repositories/photo_repository.dart';
import '../../../../data/repositories/trip_repository.dart';
import '../../../core/format.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/charts.dart';
import '../../../core/widgets/stat.dart';
import '../view_models/stats_view_model.dart';

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  late final StatsViewModel _vm = StatsViewModel(
    context.read<TripRepository>(),
    context.read<PhotoRepository>(),
    context.read<NoteRepository>(),
  )..load();

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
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
            'İstatistik',
            style: TextStyle(fontFamily: AppTheme.serif, color: p.ink),
          ),
        ),
        body: _vm.loading
            ? const Center(child: CircularProgressIndicator())
            : _vm.trips.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(
                    'İlk gezini kaydettiğinde burada toplamların ve '
                    'haftalık grafiğin çıkacak.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: p.inkSoft),
                  ),
                ),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                children: [
                  _Hero(vm: _vm),
                  const SizedBox(height: 24),
                  _Tiles(vm: _vm),
                  const SizedBox(height: 28),
                  _DistanceCard(vm: _vm),
                ],
              ),
      ),
    );
  }
}

/// Büyük toplam mesafe: ekranın tek "kahraman" sayısı.
class _Hero extends StatelessWidget {
  const _Hero({required this.vm});
  final StatsViewModel vm;

  @override
  Widget build(BuildContext context) {
    final p = GezginPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          Fmt.distance(vm.totalDistanceM),
          style: TextStyle(
            fontFamily: AppTheme.serif,
            fontSize: 48,
            height: 1.1,
            color: p.ink,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'toplam yol · ${vm.trips.length} gezi',
          style: TextStyle(color: p.inkSoft, fontSize: 15),
        ),
      ],
    );
  }
}

class _Tiles extends StatelessWidget {
  const _Tiles({required this.vm});
  final StatsViewModel vm;

  @override
  Widget build(BuildContext context) {
    final p = GezginPalette.of(context);
    final longest = vm.longest!;
    final tiles = [
      Stat(label: 'Süre', value: Fmt.duration(vm.totalDuration)),
      Stat(label: 'En uzun', value: Fmt.distance(longest.distanceM)),
      Stat(
        label: 'Adım',
        value: vm.totalSteps == null ? '—' : Fmt.count(vm.totalSteps!),
      ),
      Stat(
        label: 'Ort. gezi',
        value: Fmt.distance(vm.totalDistanceM / vm.trips.length),
      ),
      Stat(label: 'Fotoğraf', value: Fmt.count(vm.photoCount)),
      Stat(label: 'Not', value: Fmt.count(vm.noteCount)),
    ];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.line),
      ),
      child: Column(
        children: [
          for (var r = 0; r < tiles.length; r += 2) ...[
            if (r > 0) const SizedBox(height: 16),
            Row(
              children: [
                Expanded(child: tiles[r]),
                Expanded(child: tiles[r + 1]),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _DistanceCard extends StatelessWidget {
  const _DistanceCard({required this.vm});
  final StatsViewModel vm;

  @override
  Widget build(BuildContext context) {
    final p = GezginPalette.of(context);
    final weekly = vm.period == StatsPeriod.week;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                weekly ? 'Haftalık mesafe (km)' : 'Aylık mesafe (km)',
                style: TextStyle(
                  fontFamily: AppTheme.serif,
                  fontSize: 20,
                  color: p.ink,
                ),
              ),
            ),
            SegmentedButton<StatsPeriod>(
              showSelectedIcon: false,
              style: const ButtonStyle(visualDensity: VisualDensity.compact),
              segments: const [
                ButtonSegment(value: StatsPeriod.week, label: Text('Hafta')),
                ButtonSegment(value: StatsPeriod.month, label: Text('Ay')),
              ],
              selected: {vm.period},
              onSelectionChanged: (s) => vm.setPeriod(s.first),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          weekly ? 'Son 8 hafta' : 'Son 6 ay',
          style: TextStyle(color: p.inkSoft),
        ),
        const SizedBox(height: 20),
        SizedBox(
          height: 220,
          child: DistanceBarChart(
            buckets: vm.buckets,
            label: (d) => weekly
                ? DateFormat('d MMM', 'tr').format(d)
                : DateFormat('MMM', 'tr').format(d),
            tooltipTitle: (d) => weekly
                ? '${DateFormat('d MMMM', 'tr').format(d)} haftası'
                : DateFormat('MMMM y', 'tr').format(d),
          ),
        ),
      ],
    );
  }
}
