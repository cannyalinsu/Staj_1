import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/geometry.dart';
import '../../../core/format.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/plan_painter.dart';
import '../view_models/plan_editor_view_model.dart';

class PlanEditorScreen extends ConsumerWidget {
  const PlanEditorScreen({super.key, required this.roomId});
  final int roomId;

  Future<bool> _confirmDiscard(BuildContext context) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Değişiklikler kaydedilmedi'),
          content: const Text('Çıkarsan plandaki düzenlemeler kaybolur.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Düzenlemeye dön'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Çık'),
            ),
          ],
        ),
      ) ??
      false;

  /// PopScope.canPop yeni durumla güncellensin diye bir kare bekleyip çıkar.
  Future<void> _popAfterRebuild(BuildContext context) async {
    await WidgetsBinding.instance.endOfFrame;
    if (context.mounted) context.pop();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = planEditorProvider(roomId);
    final async = ref.watch(provider);
    final vm = ref.read(provider.notifier);
    final s = async.value;
    final t = Theme.of(context).textTheme;
    final p = OdaPalette.of(context);

    return PopScope(
      canPop: !(s?.dirty ?? false),
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmDiscard(context) && context.mounted) {
          vm.discard();
          _popAfterRebuild(context);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Planı düzenle'),
          actions: [
            if (s != null)
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: FilledButton(
                  onPressed: s.dirty
                      ? () async {
                          await vm.save();
                          if (context.mounted) _popAfterRebuild(context);
                        }
                      : null,
                  child: const Text('Kaydet'),
                ),
              ),
          ],
        ),
        body: switch (async) {
          AsyncData(:final value) when value.points.length < 3 => const Center(
            child: Text('Önce odayı ölç'),
          ),
          AsyncData(:final value) => Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Row(
                  children: [
                    Text(
                      squareMeters(value.area),
                      style: t.titleLarge?.copyWith(
                        fontFeatures: AppTheme.figures,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Köşeyi sürükle · ölçüye dokun · + ile köşe ekle',
                        style: t.bodySmall?.copyWith(color: p.inkSoft),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _Canvas(roomId: roomId, state: value),
              ),
              _Toolbar(roomId: roomId, state: value),
            ],
          ),
          AsyncError(:final error) => Center(child: Text('$error')),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ),
    );
  }
}

class _Canvas extends ConsumerStatefulWidget {
  const _Canvas({required this.roomId, required this.state});
  final int roomId;
  final PlanEditorState state;

  @override
  ConsumerState<_Canvas> createState() => _CanvasState();
}

class _CanvasState extends ConsumerState<_Canvas> {
  PlanTransform? _t;
  Size? _size;
  int? _drag;

  PlanEditorViewModel get _vm =>
      ref.read(planEditorProvider(widget.roomId).notifier);
  List<Vec2> get _pts => widget.state.points;

  @override
  void didUpdateWidget(_Canvas old) {
    super.didUpdateWidget(old);
    // Sürüklerken ölçek sabit kalsın; bitince yeniden sığdır.
    if (_drag == null && old.state.points != _pts) _t = null;
  }

  int? _hitCorner(Offset o) {
    final t = _t!;
    for (var i = 0; i < _pts.length; i++) {
      if ((t.toScreen(_pts[i]) - o).distance < 28) return i;
    }
    return null;
  }

  int? _hitMidpoint(Offset o) {
    final t = _t!;
    for (var i = 0; i < _pts.length; i++) {
      final mid =
          (t.toScreen(_pts[i]) + t.toScreen(_pts[(i + 1) % _pts.length])) / 2;
      if ((mid - o).distance < 22) return i;
    }
    return null;
  }

  int? _hitLabel(Offset o) {
    for (var i = 0; i < _pts.length; i++) {
      if ((dimensionAnchor(_t!, _pts, i) - o).distance < 30) return i;
    }
    return null;
  }

  Future<void> _editLength(int edge) async {
    final current = (_pts[(edge + 1) % _pts.length] - _pts[edge]).length;
    final v = await showLengthDialog(context, current);
    if (v != null) _vm.setLength(edge, v);
  }

  @override
  Widget build(BuildContext context) {
    final p = OdaPalette.of(context);
    return LayoutBuilder(
      builder: (context, c) {
        final size = c.biggest;
        if (_t == null || _size != size) {
          _t = PlanTransform.fit(_pts, size);
          _size = size;
        }
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) {
            final o = d.localPosition;
            final corner = _hitCorner(o);
            if (corner != null) return _vm.select(corner);
            final label = _hitLabel(o);
            if (label != null) {
              _editLength(label);
              return;
            }
            _vm.select(null);
          },
          onPanStart: (d) {
            final o = d.localPosition;
            var i = _hitCorner(o);
            if (i != null) {
              _vm.beginDrag(i);
            } else if (_hitMidpoint(o) case final edge?) {
              i = _vm.insert(edge);
            }
            _drag = i;
          },
          onPanUpdate: (d) {
            final i = _drag;
            if (i != null) _vm.dragTo(i, _t!.toWorld(d.localPosition));
          },
          onPanEnd: (_) => setState(() {
            _drag = null;
            _t = null;
          }),
          child: CustomPaint(
            size: Size.infinite,
            painter: PlanPainter(
              points: _pts,
              transform: _t!,
              palette: p,
              labelStyle: Theme.of(context).textTheme.labelMedium!,
              editing: true,
              selected: widget.state.selected,
            ),
          ),
        );
      },
    );
  }
}

class _Toolbar extends ConsumerWidget {
  const _Toolbar({required this.roomId, required this.state});
  final int roomId;
  final PlanEditorState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vm = ref.read(planEditorProvider(roomId).notifier);
    final p = OdaPalette.of(context);
    Widget tool(IconData icon, String label, VoidCallback? onTap) => Expanded(
      child: TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          foregroundColor: p.ink,
          padding: const EdgeInsets.symmetric(vertical: 10),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [Icon(icon), const SizedBox(height: 2), Text(label)],
        ),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.card,
        border: Border(top: BorderSide(color: p.grid)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            tool(Icons.undo, 'Geri al', state.history.isEmpty ? null : vm.undo),
            tool(Icons.crop_square, 'Dikleştir', vm.square),
            tool(
              Icons.delete_outline,
              'Köşeyi sil',
              state.selected != null && state.points.length > 3
                  ? vm.removeSelected
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

/// Kenar uzunluğu (m) sorar. Denetleyici kapanış animasyonu bitmeden
/// atılmasın diye elle dispose edilmez.
Future<double?> showLengthDialog(BuildContext context, double current) {
  final c = TextEditingController(
    text: current.toStringAsFixed(2).replaceAll('.', ','),
  );
  double? parse() => double.tryParse(c.text.trim().replaceAll(',', '.'));
  void submit(BuildContext ctx) {
    final v = parse();
    if (v != null && v > 0.1 && v <= 50) Navigator.pop(ctx, v);
  }

  return showDialog<double>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Duvar uzunluğu'),
      content: TextField(
        controller: c,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: const InputDecoration(suffixText: 'm'),
        onSubmitted: (_) => submit(ctx),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Vazgeç'),
        ),
        FilledButton(onPressed: () => submit(ctx), child: const Text('Tamam')),
      ],
    ),
  );
}
