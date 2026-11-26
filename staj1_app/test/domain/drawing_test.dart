import 'package:flutter_test/flutter_test.dart';
import 'package:staj1_app/domain/models/drawing.dart';

void main() {
  const pen = Stroke(
    tool: StrokeTool.pen,
    color: 0xFF1F1F1F,
    width: 0.008,
    points: [Offset(0.1, 0.2), Offset(0.15, 0.25), Offset(0.2, 0.3)],
  );
  const eraser = Stroke(
    tool: StrokeTool.eraser,
    color: 0,
    width: 0.05,
    points: [Offset(0.5, 0.5)],
  );

  test('JSON\'a çevrilip geri okununca aynı çizim elde edilir', () {
    const drawing = Drawing(strokes: [pen, eraser], aspectRatio: 1.5);

    final restored = Drawing.fromJson(drawing.toJson());

    expect(restored, drawing);
  });

  test('koordinatlar 4 basamağa yuvarlanır', () {
    const drawing = Drawing(
      strokes: [
        Stroke(
          tool: StrokeTool.pen,
          color: 0xFF000000,
          width: 0.0081234,
          points: [Offset(0.123456789, 0.987654321)],
        ),
      ],
      aspectRatio: 1.33333333,
    );

    final restored = Drawing.fromJson(drawing.toJson());

    expect(restored.strokes.single.points.single, const Offset(0.1235, 0.9877));
    expect(restored.strokes.single.width, 0.0081);
    expect(restored.aspectRatio, 1.3333);
  });

  test('sadece silgi izi olan çizim boş sayılır', () {
    expect(const Drawing(strokes: [], aspectRatio: 1).isEmpty, isTrue);
    expect(const Drawing(strokes: [eraser], aspectRatio: 1).isEmpty, isTrue);
    expect(
      const Drawing(strokes: [pen, eraser], aspectRatio: 1).isEmpty,
      isFalse,
    );
  });

  test('bilinmeyen araç adı kaleme düşer (ileriye dönük uyumluluk)', () {
    final drawing = Drawing.fromJson(
      '{"v":2,"aspect":1,"strokes":[{"t":"laser","c":1,"w":0.01,"p":[0.1,0.1]}]}',
    );
    expect(drawing.strokes.single.tool, StrokeTool.pen);
  });

  test('contentBounds görünür çizgilerin dikey aralığını verir', () {
    const drawing = Drawing(
      strokes: [
        Stroke(
          tool: StrokeTool.pen,
          color: 0,
          width: 0.02,
          points: [Offset(0.1, 0.5), Offset(0.2, 0.7)],
        ),
        // Silgi hesaba katılmaz.
        Stroke(
          tool: StrokeTool.eraser,
          color: 0,
          width: 0.05,
          points: [Offset(0.5, 1.2)],
        ),
      ],
      aspectRatio: 1.4,
    );

    final bounds = drawing.contentBounds!;
    expect(bounds.top, closeTo(0.49, 1e-9));
    expect(bounds.bottom, closeTo(0.71, 1e-9));
    expect(const Drawing(strokes: [], aspectRatio: 1).contentBounds, isNull);
  });

  test('kağıt türü JSON\'da saklanır; eski kayıtlarda çizgili sayılır', () {
    const grid = Drawing(
      strokes: [pen],
      aspectRatio: 1,
      paper: PaperStyle.grid,
    );
    expect(Drawing.fromJson(grid.toJson()).paper, PaperStyle.grid);

    // Kağıt türü eklenmeden önceki biçim.
    final old = Drawing.fromJson('{"v":1,"aspect":1.2,"strokes":[]}');
    expect(old.paper, PaperStyle.lined);
  });
}
