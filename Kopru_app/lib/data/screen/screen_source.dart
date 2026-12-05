import 'dart:typed_data';

/// Bir ekran yakalaması. [jpeg] null ise görüntü öncekiyle aynı.
class ScreenCapture {
  const ScreenCapture(this.screenWidth, this.screenHeight, this.jpeg);
  final int screenWidth;
  final int screenHeight;
  final Uint8List? jpeg;
}

/// Ekran görüntüsü veren taraf (Windows'ta yerel kod; testlerde sahte).
abstract interface class ScreenSource {
  /// [fresh] true ise görüntü değişmemiş olsa da JPEG üretilir.
  Future<ScreenCapture> capture({
    required int maxWidth,
    required int quality,
    bool fresh = false,
  });

  void dispose();
}
