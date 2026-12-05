import '../../domain/protocol/keys.dart';

/// İşletim sistemine fare ve klavye olayı gönderen taraf.
abstract interface class InputSink {
  /// Göreli imleç hareketi (ekran pikseli).
  void move(int dx, int dy);

  /// İmleci birincil ekranda bir noktaya götürür (0..1).
  void moveTo(double x, double y);
  void button(MouseButton button, {required bool down});
  void click(MouseButton button, int count);

  /// Tekerlek birimi: 120 = bir çentik; pozitif dikey = yukarı.
  void wheel(int vertical, int horizontal);
  void type(String text);

  /// [key] doğrulanmış tuş adı ([Keys.isValid]).
  void press(String key, Set<Modifier> mods);
}

/// Windows dışında (testler, Android) hiçbir şey yapmaz.
class NoopInputSink implements InputSink {
  const NoopInputSink();
  @override
  void move(int dx, int dy) {}
  @override
  void moveTo(double x, double y) {}
  @override
  void button(MouseButton button, {required bool down}) {}
  @override
  void click(MouseButton button, int count) {}
  @override
  void wheel(int vertical, int horizontal) {}
  @override
  void type(String text) {}
  @override
  void press(String key, Set<Modifier> mods) {}
}
