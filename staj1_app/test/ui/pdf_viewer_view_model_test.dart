import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:staj1_app/domain/models/drawing.dart';
import 'package:staj1_app/domain/models/note_pdf.dart';
import 'package:staj1_app/ui/features/pdf_viewer/view_models/pdf_viewer_view_model.dart';

import '../testing/fakes.dart';

void main() {
  const pdf = NotePdf(file: 'a.pdf', title: 'Ders.pdf');

  Future<PdfViewerViewModel> open({
    NotePdf initial = pdf,
    FakePdfRenderer? renderer,
  }) async {
    final vm = PdfViewerViewModel(
      renderer: renderer ?? FakePdfRenderer(),
      initial: initial,
      path: '/x/a.pdf',
    );
    await vm.load();
    return vm;
  }

  void line(PdfViewerViewModel vm, int page) {
    vm.startStroke(page, const Offset(0.1, 0.1));
    vm.extendStroke(const Offset(0.3, 0.3));
    vm.endStroke();
  }

  test('PDF açılır, sayfa sayısı ve boyutu okunur', () async {
    final renderer = FakePdfRenderer(pageCount: 5);
    final vm = await open(renderer: renderer);

    expect(renderer.openedPaths, ['/x/a.pdf']);
    expect(vm.pageCount, 5);
    expect(vm.pageSize(1), const Size(600, 800));
    expect(vm.error, isNull);
  });

  test('açılamayan PDF hata olarak gösterilir', () async {
    final vm = await open(renderer: FakePdfRenderer(fail: true));
    expect(vm.error, isNotNull);
    expect(vm.pageCount, 0);
  });

  test('not alma kapalıyken çizim yapılmaz', () async {
    final vm = await open();
    line(vm, 1);
    expect(vm.strokesOf(1), isEmpty);
  });

  test(
    'sayfalara ayrı ayrı not alınır ve sonuçta sayfa oranıyla saklanır',
    () async {
      final vm = await open();
      vm.toggleAnnotating();
      line(vm, 1);
      line(vm, 3);
      line(vm, 3);

      final result = vm.result;
      expect(result.annotations.keys, unorderedEquals([1, 3]));
      expect(result.annotations[3]!.strokes, hasLength(2));
      expect(result.annotations[1]!.aspectRatio, 800 / 600);
      expect(result.annotatedPageCount, 2);
    },
  );

  test(
    'geri al / yinele farklı sayfalardaki değişiklikleri sırayla geri alır',
    () async {
      final vm = await open();
      vm.toggleAnnotating();
      line(vm, 1);
      line(vm, 2);

      vm.undo();
      expect(vm.strokesOf(2), isEmpty);
      expect(vm.strokesOf(1), hasLength(1));

      vm.undo();
      expect(vm.strokesOf(1), isEmpty);

      vm.redo();
      expect(vm.strokesOf(1), hasLength(1));
    },
  );

  test('sayfayı temizle geri alınabilir', () async {
    final vm = await open();
    vm.toggleAnnotating();
    line(vm, 2);
    vm.clearPage(2);
    expect(vm.strokesOf(2), isEmpty);

    vm.undo();
    expect(vm.strokesOf(2), hasLength(1));
  });

  test(
    'önceki notlar yüklenir; değişiklik yoksa sonuç aynı nesnedir',
    () async {
      final initial = NotePdf(
        file: 'a.pdf',
        title: 'Ders.pdf',
        annotations: {
          2: const Drawing(
            strokes: [
              Stroke(
                tool: StrokeTool.pen,
                color: 0,
                width: 0.01,
                points: [Offset(0.5, 0.5)],
              ),
            ],
            aspectRatio: 800 / 600,
            paper: PaperStyle.blank,
          ),
        },
      );
      final vm = await open(initial: initial);

      expect(vm.strokesOf(2), hasLength(1));
      expect(vm.result, same(initial));
    },
  );

  test('sadece silgi izi kalan sayfa sonuçtan düşer', () async {
    final vm = await open();
    vm.toggleAnnotating();
    vm.selectTool(StrokeTool.eraser);
    line(vm, 1);

    expect(vm.result.annotations, isEmpty);
  });

  test('sayfa resimleri önbellekten gelir', () async {
    final vm = await open();
    final first = vm.pageImage(1, 300);
    expect(vm.pageImage(1, 300), same(first));
  });
}
