import 'package:material_ui/material_ui.dart';

import '../../../domain/models/drawing.dart';
import 'drawing_painter.dart';

/// Bir çizimin küçük, dokunulamayan önizlemesi.
///
/// [maxHeight] verilirse ve sayfa bu yükseklikten uzunsa, sayfanın boş
/// üst kısmı yerine çizimin bulunduğu bölge gösterilir.
class DrawingPreview extends StatelessWidget {
  const DrawingPreview({super.key, required this.drawing, this.maxHeight});

  final Drawing drawing;
  final double? maxHeight;

  /// Çizimin üstünde bırakılacak boşluk (sayfa genişliğine oranla).
  static const _topPadding = 0.04;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final pageHeight = width * drawing.aspectRatio;
        final maxHeight = this.maxHeight;
        final height = maxHeight == null
            ? pageHeight
            : pageHeight.clamp(0.0, maxHeight);

        // Pencere sayfadan küçükse, çizimin başladığı yere kaydır.
        var scrollY = 0.0;
        final bounds = drawing.contentBounds;
        if (height < pageHeight && bounds != null) {
          final contentHeight = (bounds.bottom - bounds.top) * width;
          final startY = (bounds.top - _topPadding) * width;
          // Çizim pencereye sığıyorsa ortala, sığmıyorsa üstünden başlat.
          scrollY = contentHeight < height
              ? (bounds.top * width + contentHeight / 2 - height / 2)
              : startY;
          scrollY = scrollY.clamp(0.0, pageHeight - height);
        }

        return ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            width: width,
            height: height,
            child: ClipRect(
              child: OverflowBox(
                alignment: Alignment.topCenter,
                minHeight: pageHeight,
                maxHeight: pageHeight,
                child: Transform.translate(
                  offset: Offset(0, -scrollY),
                  child: CustomPaint(
                    size: Size(width, pageHeight),
                    painter: PaperPainter(drawing.paper),
                    foregroundPainter: StrokesPainter(strokes: drawing.strokes),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
