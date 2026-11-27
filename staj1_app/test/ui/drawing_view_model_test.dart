import 'package:flutter_test/flutter_test.dart';
import 'package:staj1_app/domain/models/drawing.dart';
import 'package:staj1_app/ui/features/drawing/view_models/drawing_view_model.dart';

void main() {
  /// (0.1, 0.1)'den (0.3, 0.3)'e bir çizgi çizer.
  void drawLine(DrawingViewModel vm, {double offset = 0}) {
    vm.startStroke(Offset(0.1 + offset, 0.1));
    vm.extendStroke(Offset(0.2 + offset, 0.2));
    vm.extendStroke(Offset(0.3 + offset, 0.3));
    vm.endStroke();
  }

  test('çizilen darbe kaydedilir, sonuç sayfa oranını taşır', () {
    final vm = DrawingViewModel()..ensureAspectRatio(1.6);
    drawLine(vm);

    expect(vm.strokes, hasLength(1));
    expect(vm.strokes.single.points, hasLength(3));
    expect(vm.result!.aspectRatio, 1.6);
  });

  test('sayfa kısalmaz: ekran dönse ya da klavye açık olsa da oran korunur', () {
    final vm = DrawingViewModel()
      ..ensureAspectRatio(1.6)
      ..ensureAspectRatio(0.5);
    expect(vm.aspectRatio, 1.6);
  });

  test('daha uzun ekranda sayfa aşağı uzar ve ekranı doldurur', () {
    final vm = DrawingViewModel()
      ..ensureAspectRatio(1.4)
      ..ensureAspectRatio(1.9);
    expect(vm.aspectRatio, 1.9);
  });

  test('çok yakın noktalar eklenmez', () {
    final vm = DrawingViewModel();
    vm.startStroke(const Offset(0.1, 0.1));
    vm.extendStroke(const Offset(0.1001, 0.1001));
    vm.endStroke();

    expect(vm.strokes.single.points, hasLength(1));
  });

  test('geri al ve yinele', () {
    final vm = DrawingViewModel();
    drawLine(vm);
    drawLine(vm, offset: 0.4);
    expect(vm.strokes, hasLength(2));

    vm.undo();
    expect(vm.strokes, hasLength(1));
    expect(vm.canRedo, isTrue);

    vm.redo();
    expect(vm.strokes, hasLength(2));
  });

  test('yeni çizgi çizilince yinele geçmişi silinir', () {
    final vm = DrawingViewModel();
    drawLine(vm);
    vm.undo();
    drawLine(vm, offset: 0.4);

    expect(vm.canRedo, isFalse);
  });

  test('temizle geri alınabilir', () {
    final vm = DrawingViewModel();
    drawLine(vm);
    vm.clear();
    expect(vm.strokes, isEmpty);

    vm.undo();
    expect(vm.strokes, hasLength(1));
  });

  test('silgi seçiliyken renk seçmek kaleme geçirir', () {
    final vm = DrawingViewModel()..selectTool(StrokeTool.eraser);
    vm.selectColor(drawingColors[1]);

    expect(vm.tool, StrokeTool.pen);
    expect(vm.color, drawingColors[1]);
  });

  test('fosforlu kalemin rengi kalemden ayrı tutulur', () {
    final vm = DrawingViewModel()..selectColor(drawingColors[2]);
    vm.selectTool(StrokeTool.highlighter);

    expect(
      vm.color,
      drawingColors[4],
      reason: 'varsayılan fosforlu rengi sarı',
    );
  });

  test('görünür çizgi yoksa sonuç null olur (çizim kaldırılır)', () {
    final vm = DrawingViewModel()..selectTool(StrokeTool.eraser);
    drawLine(vm);

    expect(vm.result, isNull);
  });

  test('hiç değişiklik yapılmazsa ilk çizim aynen döner', () {
    const initial = Drawing(
      strokes: [
        Stroke(
          tool: StrokeTool.pen,
          color: 0xFF000000,
          width: 0.008,
          points: [Offset(0.1, 0.1)],
        ),
      ],
      aspectRatio: 1.2,
    );
    final vm = DrawingViewModel(initial: initial);

    expect(vm.result, same(initial));
  });

  test('iptal edilen darbe kaydedilmez', () {
    final vm = DrawingViewModel();
    vm.startStroke(const Offset(0.1, 0.1));
    vm.extendStroke(const Offset(0.3, 0.3));
    vm.cancelStroke();
    vm.endStroke();

    expect(vm.strokes, isEmpty);
  });

  group('kağıt türü', () {
    test('yeni çizim varsayılan kağıtla başlar', () {
      final vm = DrawingViewModel(defaultPaper: PaperStyle.grid);
      expect(vm.paper, PaperStyle.grid);
    });

    test('mevcut çizim kendi kağıdını korur', () {
      final vm = DrawingViewModel(
        initial: const Drawing(
          strokes: [],
          aspectRatio: 1,
          paper: PaperStyle.blank,
        ),
        defaultPaper: PaperStyle.grid,
      );
      expect(vm.paper, PaperStyle.blank);
    });

    test('kağıt değişince sonuca yansır ve tercih bildirilir', () {
      PaperStyle? remembered;
      final vm = DrawingViewModel(onPaperChanged: (p) => remembered = p);
      drawLine(vm);
      vm.setPaper(PaperStyle.grid);

      expect(vm.result!.paper, PaperStyle.grid);
      expect(remembered, PaperStyle.grid);
    });

    test('sadece kağıt değişse de çizim değişmiş sayılır', () {
      const initial = Drawing(
        strokes: [
          Stroke(
            tool: StrokeTool.pen,
            color: 0xFF000000,
            width: 0.008,
            points: [Offset(0.1, 0.1)],
          ),
        ],
        aspectRatio: 1.2,
      );
      final vm = DrawingViewModel(initial: initial)..setPaper(PaperStyle.blank);

      expect(vm.result, isNot(same(initial)));
      expect(vm.result!.strokes, initial.strokes);
      expect(vm.result!.paper, PaperStyle.blank);
    });
  });
}
