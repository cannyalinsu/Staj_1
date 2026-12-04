/// Yazı alanındaki değişimi tuş vuruşlarına çevirir: önce [deletions] kez
/// geri silme, sonra [insert] metni.
class TextDelta {
  const TextDelta(this.deletions, this.insert);
  final int deletions;
  final String insert;

  bool get isEmpty => deletions == 0 && insert.isEmpty;

  /// Ortak önekten sonrası silinip yeniden yazılır. Klavyenin otomatik
  /// düzeltmesi bir kelimeyi değiştirdiğinde de doğru sonuç verir.
  factory TextDelta.between(String before, String after) {
    var i = 0;
    final n = before.length < after.length ? before.length : after.length;
    while (i < n && before.codeUnitAt(i) == after.codeUnitAt(i)) {
      i++;
    }
    return TextDelta(before.length - i, after.substring(i));
  }
}
