import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/drawing.dart';
import '../../../core/widgets/dialogs.dart';
import '../../../core/widgets/drawing_painter.dart';
import '../view_models/drawing_view_model.dart';

/// Tam ekran el yazısı / çizim sayfası.
///
/// Kapanırken (geri tuşu dahil) çizimi sonuç olarak döndürür:
/// `Drawing?` — görünür çizgi yoksa `null`.
class DrawingScreen extends StatefulWidget {
  const DrawingScreen({super.key, required this.createViewModel});

  final DrawingViewModel Function() createViewModel;

  @override
  State<DrawingScreen> createState() => _DrawingScreenState();
}

class _DrawingScreenState extends State<DrawingScreen> {
  late final DrawingViewModel _vm = widget.createViewModel();
  final _cache = StrokesPictureCache();

  /// Aynı anda tek parmakla çizilir; ikinci parmak yok sayılır.
  int? _activePointer;

  @override
  void dispose() {
    _cache.dispose();
    _vm.dispose();
    super.dispose();
  }

  void _finish() => Navigator.of(context).pop<Drawing?>(_vm.result);

  Future<void> _clear() async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Sayfa temizlensin mi?',
      message: 'Tüm çizgiler silinir. "Geri al" ile geri getirebilirsin.',
      confirmLabel: 'Temizle',
    );
    if (confirmed) _vm.clear();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<Drawing?>(
      // Geri tuşu/hareketi de çizimi kaydederek kapatsın.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _finish();
      },
      child: ListenableBuilder(
        listenable: _vm,
        builder: (context, _) => Scaffold(
          appBar: AppBar(
            title: const Text('El yazısı'),
            leading: IconButton(
              tooltip: 'Bitti',
              icon: const Icon(Icons.check),
              onPressed: _finish,
            ),
            actions: [
              IconButton(
                tooltip: 'Geri al',
                icon: const Icon(Icons.undo),
                onPressed: _vm.canUndo ? _vm.undo : null,
              ),
              IconButton(
                tooltip: 'Yinele',
                icon: const Icon(Icons.redo),
                onPressed: _vm.canRedo ? _vm.redo : null,
              ),
              PopupMenuButton<PaperStyle>(
                tooltip: 'Kağıt türü',
                icon: Icon(_paperIcon(_vm.paper)),
                initialValue: _vm.paper,
                onSelected: _vm.setPaper,
                itemBuilder: (context) => [
                  for (final style in PaperStyle.values)
                    CheckedPopupMenuItem(
                      value: style,
                      checked: style == _vm.paper,
                      child: Text(_paperLabel(style)),
                    ),
                ],
              ),
              IconButton(
                tooltip: 'Sayfayı temizle',
                icon: const Icon(Icons.layers_clear_outlined),
                onPressed: _vm.strokes.isEmpty ? null : _clear,
              ),
            ],
          ),
          body: SafeArea(
            child: Column(
              children: [
                Expanded(child: _buildCanvas()),
                _Toolbar(viewModel: _vm),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCanvas() {
    return LayoutBuilder(
      builder: (context, constraints) {
        const margin = 12.0;
        final available = Size(
          constraints.maxWidth - margin * 2,
          constraints.maxHeight - margin * 2,
        );
        // Yeni çizimde sayfa ekrana tam oturur; eski çizim kendi oranını korur.
        _vm.ensureAspectRatio(available.height / available.width);
        final aspect = _vm.aspectRatio!;
        var width = available.width;
        if (width * aspect > available.height) width = available.height / aspect;
        final pageSize = Size(width, width * aspect);

        Offset normalize(Offset local) => local / pageSize.width;

        return Center(
          child: Material(
            elevation: 2,
            borderRadius: BorderRadius.circular(8),
            clipBehavior: Clip.antiAlias,
            child: Listener(
              // Ham dokunma olayları: GestureDetector'ın aksine ilk temastan
              // itibaren çizer, küçük noktaları da yakalar.
              onPointerDown: (e) {
                if (_activePointer != null) {
                  // İkinci parmak: yakınlaştırma vb. olabilir, çizimi iptal et.
                  _vm.cancelStroke();
                  return;
                }
                _activePointer = e.pointer;
                _vm.startStroke(normalize(e.localPosition));
              },
              onPointerMove: (e) {
                if (e.pointer == _activePointer) {
                  _vm.extendStroke(normalize(e.localPosition));
                }
              },
              onPointerUp: (e) {
                if (e.pointer != _activePointer) return;
                _activePointer = null;
                _vm.endStroke();
              },
              onPointerCancel: (e) {
                if (e.pointer != _activePointer) return;
                _activePointer = null;
                _vm.cancelStroke();
              },
              child: CustomPaint(
                key: const Key('drawing-canvas'),
                size: pageSize,
                painter: PaperPainter(_vm.paper),
                foregroundPainter: StrokesPainter(
                  strokes: _vm.strokes,
                  activeStroke: _vm.activeStroke,
                  cache: _cache,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

String _paperLabel(PaperStyle style) => switch (style) {
      PaperStyle.lined => 'Çizgili',
      PaperStyle.grid => 'Kareli',
      PaperStyle.blank => 'Boş',
    };

IconData _paperIcon(PaperStyle style) => switch (style) {
      PaperStyle.lined => Icons.notes,
      PaperStyle.grid => Icons.grid_4x4,
      PaperStyle.blank => Icons.crop_portrait,
    };

/// Alttaki araç çubuğu: kalem / fosforlu / silgi, renkler ve kalınlık.
class _Toolbar extends StatelessWidget {
  const _Toolbar({required this.viewModel});

  final DrawingViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final vm = viewModel;
    final colors = Theme.of(context).colorScheme;
    final showColors = vm.tool != StrokeTool.eraser;

    return Material(
      color: colors.surfaceContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SegmentedButton<StrokeTool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: StrokeTool.pen,
                  icon: Icon(Icons.edit),
                  label: Text('Kalem'),
                ),
                ButtonSegment(
                  value: StrokeTool.highlighter,
                  icon: Icon(Icons.highlight),
                  label: Text('Fosforlu'),
                ),
                ButtonSegment(
                  value: StrokeTool.eraser,
                  icon: Icon(Icons.auto_fix_normal),
                  label: Text('Silgi'),
                ),
              ],
              selected: {vm.tool},
              onSelectionChanged: (s) => vm.selectTool(s.single),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 48,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (showColors)
                    for (final c in drawingColors)
                      _ColorDot(
                        color: Color(c),
                        selected: vm.color == c,
                        onTap: () => vm.selectColor(c),
                      ),
                  if (vm.tool == StrokeTool.pen) ...[
                    const SizedBox(width: 8),
                    for (var i = 0; i < penWidths.length; i++)
                      _WidthDot(
                        size: 6.0 + i * 5,
                        selected: vm.penWidthIndex == i,
                        onTap: () => vm.selectPenWidth(i),
                      ),
                  ],
                  if (!showColors)
                    Text(
                      'Silmek istediğin yerin üzerinden geç',
                      style: Theme.of(context).textTheme.bodyMedium,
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

class _ColorDot extends StatelessWidget {
  const _ColorDot({required this.color, required this.selected, required this.onTap});

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final outline = Theme.of(context).colorScheme.primary;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Renk',
      child: InkResponse(
        onTap: onTap,
        radius: 22,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? outline : Colors.black12,
                width: selected ? 3 : 1,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WidthDot extends StatelessWidget {
  const _WidthDot({required this.size, required this.selected, required this.onTap});

  final double size;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Kalınlık',
      child: InkResponse(
        onTap: onTap,
        radius: 22,
        child: Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: selected ? colors.secondaryContainer : null,
          ),
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: colors.onSurface,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
    );
  }
}
