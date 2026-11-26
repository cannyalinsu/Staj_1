/// Arama için metni sadeleştirir: küçük harfe çevirir ve Türkçe
/// I/İ/ı farkını yok sayar. Böylece "ISTANBUL", "İstanbul" ve
/// "istanbul" aramaları birbirini bulur.
String normalizeForSearch(String text) {
  return text
      .replaceAll('İ', 'i')
      .replaceAll('I', 'i')
      .replaceAll('ı', 'i')
      .toLowerCase();
}
