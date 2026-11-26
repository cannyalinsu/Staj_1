import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' show Size;

import 'package:pdfx/pdfx.dart' as pdfx;

/// Açılmış bir PDF: sayfa sayısı, sayfa boyutları ve sayfa resimleri.
abstract class OpenedPdf {
  int get pageCount;

  /// Sayfanın PDF'teki boyutu (nokta cinsinden). [page] 1'den başlar.
  Size pageSize(int page);

  /// Sayfayı [widthPx] piksel genişliğinde PNG olarak çizer.
  Future<Uint8List> renderPage(int page, int widthPx);

  Future<void> close();
}

/// PDF dosyalarını açar. Android'in yerleşik PDF motorunu (PdfRenderer)
/// kullanan `pdfx` paketiyle çalışır.
class PdfRendererService {
  Future<OpenedPdf> open(String path) async {
    final document = await pdfx.PdfDocument.openFile(path);
    // Sayfa boyutlarını baştan bir kez oku: liste kaydırılırken her sayfanın
    // yerini (yüksekliğini) önceden bilmek gerekiyor.
    final sizes = <Size>[];
    for (var i = 1; i <= document.pagesCount; i++) {
      final page = await document.getPage(i);
      sizes.add(Size(page.width, page.height));
      await page.close();
    }
    return _PdfxDocument(document, sizes);
  }
}

class _PdfxDocument implements OpenedPdf {
  _PdfxDocument(this._document, this._sizes);

  final pdfx.PdfDocument _document;
  final List<Size> _sizes;

  /// Android'in PDF motoru aynı anda tek sayfa açabilir; çizimler sırayla yapılır.
  Future<void> _queue = Future.value();

  @override
  int get pageCount => _sizes.length;

  @override
  Size pageSize(int page) => _sizes[page - 1];

  @override
  Future<Uint8List> renderPage(int page, int widthPx) {
    final result = Completer<Uint8List>();
    _queue = _queue.then((_) async {
      try {
        final size = pageSize(page);
        final pdfPage = await _document.getPage(page);
        try {
          final image = await pdfPage.render(
            width: widthPx.toDouble(),
            height: (widthPx * size.height / size.width).roundToDouble(),
            format: pdfx.PdfPageImageFormat.png,
            backgroundColor: '#FFFFFF',
          );
          if (image == null) throw StateError('Sayfa $page çizilemedi.');
          result.complete(image.bytes);
        } finally {
          await pdfPage.close();
        }
      } catch (e, s) {
        result.completeError(e, s);
      }
    });
    return result.future;
  }

  @override
  Future<void> close() async {
    await _queue;
    await _document.close();
  }
}
