/// Türkçe büyük harf: i → İ, ı → I. (Dart'ın `toUpperCase`'i "gezi"yi
/// "GEZI" yapar.)
String trUpper(String s) => s.replaceAll('i', 'İ').toUpperCase();
