import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/repositories/plan_repository.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/plan_view.dart';
import '../view_models/editor_view_model.dart';

const _roomNames = [
  'Salon',
  'Mutfak',
  'Yatak odası',
  'Çocuk odası',
  'Çalışma odası',
  'Banyo',
  'Koridor',
  'Balkon',
];

class EditorScreen extends StatefulWidget {
  const EditorScreen({super.key, required this.planId});
  final int planId;

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  late final EditorViewModel _vm = EditorViewModel(context.read<PlanRepository>(), widget.planId)..load();
  final _name = TextEditingController();

  @override
  void dispose() {
    _vm.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _close() async {
    if (!_vm.dirty) return Navigator.pop(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Değişiklikler kaydedilmedi'),
        content: const Text('Çıkarsan çizdiklerin kaybolur.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Kal')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Çık')),
        ],
      ),
    );
    if (ok == true && mounted) Navigator.pop(context);
  }

  Future<void> _save() async {
    await _vm.save();
    if (mounted) Navigator.pop(context);
  }

  Future<void> _panEnd() async {
    final rect = _vm.panEnd();
    if (rect == null) return;
    final name = await _askName(title: 'Bu oda ne?', taken: _vm.plan!.rooms.map((r) => r.name).toSet());
    if (name != null) _vm.addRoom(rect, name);
  }

  Future<String?> _askName({required String title, String initial = '', Set<String> taken = const {}}) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _NameSheet(title: title, initial: initial, taken: taken),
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
        if (_name.text.isEmpty) _name.text = plan.name;
        final room = _vm.selectedRoom;
        return PopScope(
          canPop: !_vm.dirty,
          onPopInvokedWithResult: (popped, _) {
            if (!popped) _close();
          },
          child: Scaffold(
            body: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        IconButton(
                          tooltip: 'Kapat',
                          onPressed: _close,
                          icon: const Icon(Icons.close_rounded, size: 28),
                          padding: EdgeInsets.zero,
                          alignment: Alignment.centerLeft,
                        ),
                        Expanded(
                          child: TextField(
                            controller: _name,
                            style: AppText.title.copyWith(fontSize: 24, color: p.ink),
                            decoration: const InputDecoration(
                              hintText: 'Plan adı',
                              isCollapsed: true,
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                            ),
                            textCapitalization: TextCapitalization.sentences,
                            onChanged: _vm.rename,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    // Görünmez iki satır: araç değişince plan kaymasın.
                    Stack(
                      children: [
                        const Text('\n', style: AppText.body),
                        Text(
                          _vm.tool == EditTool.room
                              ? 'Oda eklemek için planda parmağını sürükle. Seçmek için odaya dokun.'
                              : 'Modemin durduğu yere dokun.',
                          style: AppText.body.copyWith(color: p.ink),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        BlockChip(
                          label: 'Oda çiz',
                          icon: Icons.crop_square_rounded,
                          selected: _vm.tool == EditTool.room,
                          onTap: () => _vm.setTool(EditTool.room),
                        ),
                        BlockChip(
                          label: 'Modem',
                          icon: Icons.router_outlined,
                          selected: _vm.tool == EditTool.router,
                          onTap: () => _vm.setTool(EditTool.router),
                        ),
                        BlockChip(
                          label: '${plan.width.round()} × ${plan.height.round()} m',
                          icon: Icons.straighten_rounded,
                          onTap: _pickSize,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    FrameCard(
                      child: PlanView(
                        plan: plan,
                        showGrid: true,
                        showSamples: false,
                        draft: _vm.draft,
                        selected: room,
                        onTap: _vm.tap,
                        onPanStart: _vm.panStart,
                        onPanUpdate: _vm.panUpdate,
                        onPanEnd: _panEnd,
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (room != null)
                      Row(
                        children: [
                          Expanded(
                            child: Text(room.name, style: AppText.heading, overflow: TextOverflow.ellipsis),
                          ),
                          BlockChip(
                            label: 'Adı',
                            icon: Icons.edit_outlined,
                            onTap: () async {
                              final n = await _askName(title: 'Oda adı', initial: room.name);
                              if (n != null) _vm.renameRoom(n);
                            },
                          ),
                          const SizedBox(width: 8),
                          BlockChip(label: 'Sil', icon: Icons.delete_outline_rounded, onTap: _vm.removeRoom),
                        ],
                      )
                    else if (_vm.tool == EditTool.router && plan.hasRouter)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: BlockChip(label: 'Modemi kaldır', icon: Icons.close_rounded, onTap: _vm.removeRouter),
                      )
                    else
                      Text(
                        'Izgaradaki her nokta 1 metre. Ölçüler kabaca olabilir.',
                        style: AppText.small.copyWith(color: p.inkSoft),
                      ),
                    const Spacer(),
                    PillButton(label: 'Kaydet', onPressed: plan.rooms.isEmpty ? null : _save),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _pickSize() async {
    final size = await showModalBottomSheet<(double, double)>(
      context: context,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Alan büyüklüğü', style: AppText.heading),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final (w, h) in EditorViewModel.sizes)
                    BlockChip(
                      label: '${w.round()} × ${h.round()} m',
                      selected: _vm.plan!.width == w && _vm.plan!.height == h,
                      onTap: () => Navigator.pop(c, (w, h)),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (size != null) _vm.setSize(size.$1, size.$2);
  }
}

class _NameSheet extends StatefulWidget {
  const _NameSheet({required this.title, required this.initial, required this.taken});
  final String title;
  final String initial;
  final Set<String> taken;

  @override
  State<_NameSheet> createState() => _NameSheetState();
}

class _NameSheetState extends State<_NameSheet> {
  late final _c = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _done([String? v]) {
    final name = (v ?? _c.text).trim();
    if (name.isNotEmpty) Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.title, style: AppText.heading),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final n in _roomNames)
                if (!widget.taken.contains(n)) BlockChip(label: n, onTap: () => _done(n)),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _c,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: 'Ya da adını yaz'),
            onSubmitted: _done,
          ),
          const SizedBox(height: 14),
          PillButton(label: 'Tamam', onPressed: _done),
        ],
      ),
    );
  }
}
