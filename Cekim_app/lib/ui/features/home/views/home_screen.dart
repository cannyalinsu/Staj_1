import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/repositories/plan_repository.dart';
import '../../../../domain/models/plan.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/plan_view.dart';
import '../../../core/widgets/signal_bits.dart';
import '../../../core/widgets/wifi_glyph.dart';
import '../../editor/views/editor_screen.dart';
import '../../measure/views/measure_screen.dart';
import '../../report/views/report_screen.dart';
import '../view_models/home_view_model.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final HomeViewModel _vm = HomeViewModel(context.read<PlanRepository>())..load();

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  Future<void> _push(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    await _vm.load();
  }

  Future<void> _newPlan() async {
    final id = await _vm.create('Evim');
    if (mounted) await _push(EditorScreen(planId: id));
  }

  Future<void> _plans() async {
    final action = await showModalBottomSheet<_SheetAction>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _PlansSheet(plans: _vm.plans, current: _vm.current),
    );
    if (action == null || !mounted) return;
    switch (action) {
      case _Open(:final plan):
        _vm.select(plan);
      case _New():
        await _newPlan();
      case _Delete(:final plan):
        final ok = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text('"${plan.name}" silinsin mi?'),
            content: const Text('Plan ve tüm ölçümleri silinir.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
              TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Sil')),
            ],
          ),
        );
        if (ok == true) await _vm.delete(plan);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) => Scaffold(
        body: SafeArea(
          child: _vm.loading
              ? const SizedBox.shrink()
              : _vm.current == null
              ? _Empty(onDraw: _newPlan, onDemo: _vm.openDemo)
              : _body(_vm.current!),
        ),
      ),
    );
  }

  Widget _body(Plan plan) {
    final p = CekimPalette.of(context);
    final field = _vm.field!;
    final advice = field.advice();
    final coverage = (field.coverage * 100).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
          child: Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: _plans,
                  borderRadius: BorderRadius.circular(10),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(plan.name, style: AppText.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                      Icon(Icons.keyboard_arrow_down_rounded, size: 30, color: p.inkSoft),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Planı düzenle',
                onPressed: () => _push(EditorScreen(planId: plan.id)),
                icon: Icon(Icons.edit_outlined, color: p.ink),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 2, 20, 0),
          child: Text(
            '${plan.rooms.length} oda · ${plan.samples.length} ölçüm · '
            '${plan.width.round()}×${plan.height.round()} m',
            style: AppText.small.copyWith(color: p.inkSoft),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            children: [
              FrameCard(
                header: Row(
                  children: [
                    Icon(Icons.circle, size: 12, color: field.isEmpty ? p.line : p.heat(coverage >= 80 ? -50 : coverage >= 50 ? -66 : -80)),
                    const SizedBox(width: 10),
                    Text(
                      field.isEmpty ? 'Henüz ölçüm yok' : 'İyi çeken alan: %$coverage',
                      style: AppText.label.copyWith(fontSize: 17),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PlanView(
                      plan: plan,
                      field: field,
                      spot: advice.hasSpot ? Offset(advice.x!, advice.y!) : null,
                    ),
                    if (!field.isEmpty)
                      const Padding(padding: EdgeInsets.fromLTRB(16, 12, 16, 14), child: HeatLegend()),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              if (plan.rooms.isEmpty)
                Text(
                  'Planda oda yok. Kalem simgesine dokunup odaları çiz.',
                  style: AppText.body.copyWith(color: p.inkSoft),
                )
              else ...[
                if (!field.isEmpty) ...[AdviceBox(advice: advice), const SizedBox(height: 18)],
                Text('Odalar', style: AppText.heading),
                const SizedBox(height: 4),
                for (final r in plan.rooms) RoomRow(room: r, field: field),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          child: Row(
            children: [
              SizedBox(
                width: 132,
                child: PillButton(
                  label: 'Rapor',
                  icon: Icons.insights_rounded,
                  outlined: true,
                  onPressed: field.isEmpty || plan.rooms.isEmpty
                      ? null
                      : () => _push(ReportScreen(plan: plan, field: field)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: PillButton(
                  label: field.isEmpty ? 'Ölçmeye başla' : 'Ölçmeye devam',
                  onPressed: plan.rooms.isEmpty ? null : () => _push(MeasureScreen(planId: plan.id)),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.onDraw, required this.onDemo});
  final VoidCallback onDraw;
  final VoidCallback onDemo;

  @override
  Widget build(BuildContext context) {
    final p = CekimPalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 20, 28, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Spacer(),
          Center(child: WifiGlyph(size: 170, color: p.excellent, bars: 2)),
          const SizedBox(height: 28),
          const Text('Evin nerede çekmiyor?', style: AppText.title, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          Text(
            'Odaları kabaca çiz, sonra telefonla oda oda dolaşıp sinyali ölç. '
            'Harita zayıf köşeleri ve güçlendiricinin yerini gösterir.',
            style: AppText.body.copyWith(color: p.inkSoft),
            textAlign: TextAlign.center,
          ),
          const Spacer(flex: 2),
          PillButton(label: 'Planı çiz', onPressed: onDraw),
          const SizedBox(height: 10),
          TextButton(
            onPressed: onDemo,
            child: Text('Örnek evi aç', style: AppText.label.copyWith(color: p.ink)),
          ),
        ],
      ),
    );
  }
}

sealed class _SheetAction {}

class _Open extends _SheetAction {
  _Open(this.plan);
  final Plan plan;
}

class _New extends _SheetAction {}

class _Delete extends _SheetAction {
  _Delete(this.plan);
  final Plan plan;
}

class _PlansSheet extends StatelessWidget {
  const _PlansSheet({required this.plans, required this.current});
  final List<Plan> plans;
  final Plan? current;

  @override
  Widget build(BuildContext context) {
    final p = CekimPalette.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 12, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('Planlar', style: AppText.heading)),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final plan in plans)
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => Navigator.pop(context, _Open(plan)),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Row(
                          children: [
                            Container(
                              width: 4,
                              height: 36,
                              decoration: BoxDecoration(
                                color: plan.id == current?.id ? p.accent : Colors.transparent,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(plan.name, style: AppText.label.copyWith(fontSize: 17)),
                                  Text(
                                    '${plan.rooms.length} oda · ${plan.samples.length} ölçüm',
                                    style: AppText.small.copyWith(color: p.inkSoft),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Sil',
                              onPressed: () => Navigator.pop(context, _Delete(plan)),
                              icon: Icon(Icons.delete_outline_rounded, color: p.inkSoft),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: BlockChip(
                label: 'Yeni plan',
                icon: Icons.add_rounded,
                onTap: () => Navigator.pop(context, _New()),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
