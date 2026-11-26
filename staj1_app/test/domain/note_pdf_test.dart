import 'package:flutter_test/flutter_test.dart';
import 'package:staj1_app/domain/models/drawing.dart';
import 'package:staj1_app/domain/models/note_pdf.dart';

void main() {
  const ink = Drawing(
    strokes: [
      Stroke(
        tool: StrokeTool.pen,
        color: 0xFF000000,
        width: 0.01,
        points: [Offset(0.2, 0.3)],
      ),
    ],
    aspectRatio: 1.4142,
    paper: PaperStyle.blank,
  );
  const eraserOnly = Drawing(
    strokes: [
      Stroke(
        tool: StrokeTool.eraser,
        color: 0,
        width: 0.05,
        points: [Offset(0.2, 0.3)],
      ),
    ],
    aspectRatio: 1.4142,
  );

  test('JSON\'a çevrilip geri okununca aynı PDF bilgisi elde edilir', () {
    const pdf = NotePdf(
      file: 'x.pdf',
      title: 'Fizik.pdf',
      annotations: {1: ink, 4: ink},
    );
    expect(NotePdf.fromJson(pdf.toJson()), pdf);
  });

  test('boş sayfa notları saklanmaz', () {
    const pdf = NotePdf(
      file: 'x.pdf',
      title: 'F.pdf',
      annotations: {1: ink, 2: eraserOnly},
    );
    final restored = NotePdf.fromJson(pdf.toJson());

    expect(restored.annotations.keys, [1]);
    expect(pdf.annotatedPageCount, 1);
  });
}
