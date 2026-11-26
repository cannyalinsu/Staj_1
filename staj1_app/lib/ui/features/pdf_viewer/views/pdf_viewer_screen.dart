import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/note_pdf.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/themes/motion.dart';
import '../../../core/widgets/drawing_painter.dart';
import '../../../core/widgets/drawing_toolbar.dart';
import '../view_models/pdf_viewer_view_model.dart';

/// PDF'i sayfa sayfa gösterir; "Not al" modunda sayfaların üzerine
/// kalemle yazılabilir.
///
/// Kapanırken (geri tuşu dahil) güncel [NotePdf]'i sonuç olarak döndürür.
class PdfViewerScreen extends StatefulWidget {
  const PdfViewerScreen({super.key, required this.createViewModel});

  final PdfViewerViewModel Function() createViewModel;

  @override
  State<PdfViewerScreen> createState() => _PdfViewerScreenState();
}

class _PdfViewerScreenState extends State<PdfViewerScreen> {
  late final PdfViewerViewModel _vm = widget.createViewModel();

  @override
  void initState() {
    super.initState();
    _vm.load();
  }

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  void _finish() => Navigator.of(context).pop<NotePdf>(_vm.result);

  @override
  Widget build(BuildContext context) {
    return PopScope<NotePdf>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _finish();
      },
      child: ListenableBuilder(
        listenable: _vm,
        builder: (context, _) => Scaffold(
          appBar: AppBar(
            leading: IconButton(
              tooltip: 'Geri',
              icon: const Icon(Icons.arrow_back),
              onPressed: _finish,
            ),
            title: Text(_vm.title, overflow: TextOverflow.ellipsis),
            actions: [
              if (_vm.isAnnotating) ...[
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
              ],
              IconButton(
                tooltip: _vm.isAnnotating
                    ? 'Not almayı bitir'
                    : 'Sayfaya not al',
                isSelected: _vm.isAnnotating,
                icon: const Icon(Icons.edit_outlined),
                selectedIcon: const Icon(Icons.edit),
                onPressed: _vm.pageCount == 0 ? null : _vm.toggleAnnotating,
              ),
            ],
          ),
          body: SafeArea(
            child: Column(
              children: [
                Reveal(
                  child: !_vm.isAnnotating
                      ? null
                      : _AnnotateHint(onScroll: _vm.toggleAnnotating),
                ),
                Expanded(child: _buildBody()),
                Reveal(
                  child: _vm.isAnnotating ? DrawingToolbar(tools: _vm) : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_vm.isLoading) return const Center(child: CircularProgressIndicator());
    if (_vm.error != null || _vm.pageCount == 0) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text(
            'PDF açılamadı. Dosya bozuk veya şifreli olabilir.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        const margin = 12.0;
        final pageWidth = constraints.maxWidth - margin * 2;
        final pixelRatio = MediaQuery.devicePixelRatioOf(context);
        // Çok büyük resimler belleği şişirir; 2000 piksel genişlik yeterli.
        final renderWidth = math.min(2000, (pageWidth * pixelRatio).round());

        return ListView.separated(
          // Not alırken tek parmak çizer; liste kaymasın.
          physics: _vm.isAnnotating
              ? const NeverScrollableScrollPhysics()
              : const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(margin),
          itemCount: _vm.pageCount,
          separatorBuilder: (_, _) => const SizedBox(height: margin),
          itemBuilder: (context, index) {
            final page = index + 1;
            final size = _vm.pageSize(page);
            return _PdfPageView(
              key: ValueKey(page),
              viewModel: _vm,
              page: page,
              width: pageWidth,
              height: pageWidth * size.height / size.width,
              renderWidth: renderWidth,
            );
          },
        );
      },
    );
  }
}

/// Tek bir PDF sayfası: altta sayfa resmi, üstte el yazısı notları.
class _PdfPageView extends StatefulWidget {
  const _PdfPageView({
    super.key,
    required this.viewModel,
    required this.page,
    required this.width,
    required this.height,
    required this.renderWidth,
  });

  final PdfViewerViewModel viewModel;
  final int page;
  final double width;
  final double height;
  final int renderWidth;

  @override
  State<_PdfPageView> createState() => _PdfPageViewState();
}

class _PdfPageViewState extends State<_PdfPageView> {
  final _cache = StrokesPictureCache();
  int? _activePointer;

  @override
  void dispose() {
    _cache.dispose();
    super.dispose();
  }

  Offset _normalize(Offset local) => local / widget.width;

  @override
  Widget build(BuildContext context) {
    final vm = widget.viewModel;
    final page = widget.page;

    return Semantics(
      label: 'Sayfa $page / ${vm.pageCount}',
      child: Material(
        elevation: 2,
        color: Colors.white,
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(
          width: widget.width,
          height: widget.height,
          child: Stack(
            fit: StackFit.expand,
            children: [
              FutureBuilder(
                future: vm.pageImage(page, widget.renderWidth),
                builder: (context, snapshot) {
                  final bytes = snapshot.data;
                  if (bytes != null) {
                    return Image.memory(
                      bytes,
                      fit: BoxFit.fill,
                      gaplessPlayback: true,
                    );
                  }
                  if (snapshot.hasError) {
                    return const Center(
                      child: Icon(Icons.broken_image_outlined),
                    );
                  }
                  return const Center(child: CircularProgressIndicator());
                },
              ),
              Listener(
                // Not alma kapalıyken dokunuşlar listeye (kaydırmaya) gider.
                behavior: vm.isAnnotating
                    ? HitTestBehavior.opaque
                    : HitTestBehavior.translucent,
                onPointerDown: (e) {
                  if (!vm.isAnnotating) return;
                  if (_activePointer != null) {
                    vm.cancelStroke();
                    return;
                  }
                  _activePointer = e.pointer;
                  vm.startStroke(page, _normalize(e.localPosition));
                },
                onPointerMove: (e) {
                  if (e.pointer == _activePointer) {
                    vm.extendStroke(_normalize(e.localPosition));
                  }
                },
                onPointerUp: (e) {
                  if (e.pointer != _activePointer) return;
                  _activePointer = null;
                  vm.endStroke();
                },
                onPointerCancel: (e) {
                  if (e.pointer != _activePointer) return;
                  _activePointer = null;
                  vm.cancelStroke();
                },
                child: CustomPaint(
                  key: ValueKey('pdf-page-$page'),
                  painter: StrokesPainter(
                    strokes: vm.strokesOf(page),
                    activeStroke: vm.activeStrokeOf(page),
                    cache: _cache,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Not alma açıkken üstte duran tek satırlık ipucu (iri bir banner yerine).
class _AnnotateHint extends StatelessWidget {
  const _AnnotateHint({required this.onScroll});

  final VoidCallback onScroll;

  @override
  Widget build(BuildContext context) {
    final p = NotesPalette.of(context);
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 4, 8, 4),
      decoration: BoxDecoration(
        color: p.sheet,
        border: Border(bottom: BorderSide(color: p.hairline)),
      ),
      child: Row(
        children: [
          Icon(Icons.edit, size: 16, color: p.inkMuted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Not alma açık — tek parmakla yaz',
              style: theme.textTheme.bodySmall?.copyWith(color: p.inkMuted),
            ),
          ),
          TextButton(onPressed: onScroll, child: const Text('Kaydır')),
        ],
      ),
    );
  }
}
