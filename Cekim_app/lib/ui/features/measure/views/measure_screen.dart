import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/repositories/plan_repository.dart';
import '../../../../data/services/wifi_service.dart';
import '../../../../domain/signal.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/plan_view.dart';
import '../../../core/widgets/wifi_glyph.dart';
import '../../report/views/report_screen.dart';
import '../view_models/measure_view_model.dart';
import 'name_permission_sheet.dart';

int barsFor(SignalLevel l) => switch (l) {
  SignalLevel.excellent => 3,
  SignalLevel.good => 2,
  SignalLevel.weak => 1,
  SignalLevel.poor => 0,
};

class MeasureScreen extends StatefulWidget {
  const MeasureScreen({super.key, required this.planId});
  final int planId;

  @override
  State<MeasureScreen> createState() => _MeasureScreenState();
}

class _MeasureScreenState extends State<MeasureScreen> {
  late final MeasureViewModel _vm;
  MeasureResult? _shown;
  bool _why = false;

  @override
  void initState() {
    super.initState();
    final wifi = context.read<WifiService>();
    _vm = MeasureViewModel(context.read<PlanRepository>(), wifi, widget.planId);
    _vm.load();
    _vm.addListener(_onChange);
    _offerName(wifi);
  }

  /// Sistem izninden önce neden istendiğini anlatır.
  Future<void> _offerName(WifiService wifi) async {
    if (!await wifi.shouldOfferName() || !mounted) return;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const NamePermissionSheet(),
    );
    if (ok == true) {
      await wifi.askForName();
    } else {
      wifi.declineName();
    }
  }

  void _onChange() {
    if (_vm.result != null && _vm.result != _shown) {
      _shown = _vm.result;
      _why = false;
    }
    final n = _vm.notice;
    if (n != null) {
      _vm.clearNotice();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(n)));
    }
  }

  @override
  void dispose() {
    _vm.removeListener(_onChange);
    _vm.dispose();
    super.dispose();
  }

  void _finish() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => ReportScreen(plan: _vm.plan!, field: _vm.field!)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = CekimPalette.of(context);
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        final plan = _vm.plan;
        if (plan == null) return const Scaffold();
        final total = plan.rooms.length;
        final done = _vm.measuredRooms;
        final next = _vm.nextRoom;
        final live = _vm.live;
        final liveLevel = live?.rssi == null || !(live?.connected ?? false) ? null : SignalLevel.of(live!.rssi!.toDouble());
        final animate = !MediaQuery.disableAnimationsOf(context);

        return Scaffold(
          body: SafeArea(
            child: Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          IconButton(
                            tooltip: 'Kapat',
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Icons.close_rounded, size: 28),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Semantics(
                              label: '$total odadan $done tanesi ölçüldü',
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: SizedBox(
                                  height: 14,
                                  child: LinearProgressIndicator(
                                    value: total == 0 ? 0 : done / total,
                                    backgroundColor: p.line,
                                    color: p.excellent,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          WifiGlyph(
                            size: 30,
                            glow: false,
                            color: liveLevel == null ? p.inkSoft : p.level(liveLevel),
                            bars: liveLevel == null ? -1 : barsFor(liveLevel),
                          ),
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 28, 0, 24),
                        // Görünmez iki satır: metin kısalınca kart kaymasın.
                        child: Stack(
                          children: [
                            Text('\n', style: AppText.body.copyWith(fontSize: 19)),
                            Text(
                          _vm.busy
                              ? 'Ölçülüyor. Telefonu sabit tut.'
                              : next != null
                              ? 'Sıradaki oda: ${next.name}. Oraya git, durduğun noktaya dokun.'
                              : 'Bütün odalar ölçüldü. İstersen başka noktalar ekle ya da bitir.',
                          style: AppText.body.copyWith(fontSize: 19, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: FrameCard(
                          header: Row(
                            children: [
                              Container(
                                width: 24,
                                height: 24,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: (liveLevel == null ? p.line : p.level(liveLevel)).withValues(alpha: 0.25),
                                ),
                                child: Icon(Icons.circle, size: 12, color: liveLevel == null ? p.inkSoft : p.level(liveLevel)),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                live == null
                                    ? '…'
                                    : !live.connected
                                    ? 'Bağlı değil'
                                    : dbm(live.rssi!.toDouble()),
                                style: AppText.label.copyWith(fontSize: 19, fontWeight: FontWeight.w800),
                              ),
                              const Spacer(),
                              if (live?.connected ?? false) _NetChip(name: live!.ssid, band: band(live.frequency)),
                            ],
                          ),
                          child: PlanView(
                            plan: plan,
                            field: _vm.field,
                            pending: _vm.pending,
                            pendingProgress: _vm.progress,
                            onTap: _vm.measureAt,
                          ),
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: TextButton.icon(
                            onPressed: plan.samples.isEmpty || _vm.busy ? null : _vm.undo,
                            icon: Icon(Icons.undo_rounded, color: p.ink),
                            label: Text('Son ölçümü sil', style: AppText.label.copyWith(color: p.ink)),
                          ),
                        ),
                      ),
                      const Spacer(),
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: PillButton(label: 'Bitir', onPressed: plan.samples.isEmpty || _vm.busy ? null : _finish),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: IgnorePointer(
                    ignoring: _vm.result == null,
                    child: AnimatedSlide(
                      offset: _vm.result == null ? const Offset(0, 1.1) : Offset.zero,
                      duration: animate ? const Duration(milliseconds: 280) : Duration.zero,
                      curve: Curves.easeOutCubic,
                      child: _shown == null ? const SizedBox.shrink() : _resultPanel(_shown!, p),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _resultPanel(MeasureResult r, CekimPalette p) {
    final level = SignalLevel.of(r.rssi);
    final color = p.level(level);
    final dark = Color.lerp(color, Colors.black, 0.35)!;
    final onColor = level == SignalLevel.excellent || level == SignalLevel.poor ? Colors.white : const Color(0xFF151515);
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
      decoration: BoxDecoration(
        color: p.tint(level),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${level.label}!', style: AppText.title.copyWith(color: p.ink)),
                    Text(dbm(r.rssi), style: AppText.heading.copyWith(color: dark)),
                  ],
                ),
              ),
              Material(
                color: Color.lerp(p.tint(level), dark, 0.12),
                shape: const StadiumBorder(),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () => setState(() => _why = !_why),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                    child: Text('Neden?', style: AppText.label.copyWith(color: p.ink)),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _why
                ? '${level.meaning} dBm sıfıra yaklaştıkça sinyal güçlenir: -50 çok iyi, -67 sınır, -80 zayıf.'
                : r.room == null
                ? 'Nokta odaların dışında kaldı.'
                : '${r.room!.name} ölçüldü.',
            style: AppText.body.copyWith(fontSize: 15, color: p.ink),
          ),
          const SizedBox(height: 16),
          PillButton(label: 'Devam', color: color, edge: dark, foreground: onColor, onPressed: _vm.dismissResult),
        ],
      ),
    );
  }
}

class _NetChip extends StatelessWidget {
  const _NetChip({required this.name, required this.band});
  final String? name;
  final String band;

  @override
  Widget build(BuildContext context) {
    final p = CekimPalette.of(context);
    return Container(
      constraints: const BoxConstraints(maxWidth: 170),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: p.line, width: 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (name != null)
            Flexible(
              child: Text(name!, overflow: TextOverflow.ellipsis, style: AppText.label.copyWith(color: p.ink)),
            ),
          if (name != null && band.isNotEmpty) const SizedBox(width: 6),
          if (band.isNotEmpty) Text(band.toUpperCase(), style: AppText.small.copyWith(fontSize: 11, color: p.inkSoft)),
        ],
      ),
    );
  }
}
