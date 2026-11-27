import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/drawing.dart';
import '../../../core/widgets/dialogs.dart';
import '../../../core/widgets/drawing_painter.dart';
import '../../../core/widgets/drawing_toolbar.dart';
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
          // Notun klavyesi kapanırken sayfa basık ölçülmesin.
          resizeToAvoidBottomInset: false,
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
                DrawingToolbar(tools: _vm),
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
        if (width * aspect > available.height) {
          width = available.height / aspect;
        }
        final pageSize = Size(width, width * aspect);

        Offset normalize(Offset local) => local / pageSize.width;

        return Center(
          child: Material(
            elevation: 1,
            shadowColor: Colors.black26,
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
