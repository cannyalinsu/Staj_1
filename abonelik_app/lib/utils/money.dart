import 'package:intl/intl.dart';

/// Kuruş cinsinden tutarı dile uygun biçimde yazar: `1299` → "₺12,99",
/// "12,99 €", "$12.99".
String formatMoney(num amountMinor, String currency, String locale) {
  final format = NumberFormat.simpleCurrency(locale: locale, name: currency);
  return format.format(amountMinor / 100);
}

/// Kuruşsuz kısa yazım (özet kartları için): `129900` → "₺1.299".
String formatMoneyShort(num amountMinor, String currency, String locale) {
  final format = NumberFormat.simpleCurrency(
    locale: locale,
    name: currency,
    decimalDigits: 0,
  );
  return format.format((amountMinor / 100).round());
}

/// Kullanıcının yazdığı tutarı kuruşa çevirir. "12,5", "12.50", "1.299,90"
/// ve "1,299.90" kabul edilir. Geçersiz ya da sıfır/negatifse `null`.
int? parseMoney(String input) {
  var text = input.trim().replaceAll(' ', '');
  if (text.isEmpty) return null;
  final lastComma = text.lastIndexOf(',');
  final lastDot = text.lastIndexOf('.');
  // Sondaki ayraç ondalık ayraçtır; diğeri binlik ayraç sayılır.
  if (lastComma > lastDot) {
    text = text.replaceAll('.', '').replaceAll(',', '.');
  } else if (lastDot > lastComma && lastComma >= 0) {
    text = text.replaceAll(',', '');
  } else if (lastDot >= 0 && text.indexOf('.') != lastDot) {
    // "1.299.000" gibi: noktalar binlik ayraç.
    text = text.replaceAll('.', '');
  }
  final value = double.tryParse(text);
  if (value == null || value <= 0 || value > 100000000) return null;
  return (value * 100).round();
}

/// Kuruşu düzenleme alanına yazılacak hale getirir: `1250` → "12,50"
/// (Türkçe/Almanca) ya da "12.50" (İngilizce).
String editableMoney(int amountMinor, String locale) {
  final format = NumberFormat.decimalPatternDigits(
    locale: locale,
    decimalDigits: 2,
  )..turnOffGrouping();
  return format.format(amountMinor / 100);
}

/// Para biriminin sembolü; kodla aynıysa (CHF) boş.
String currencySymbol(String code, String locale) {
  final symbol = NumberFormat.simpleCurrency(
    locale: locale,
    name: code,
  ).currencySymbol;
  return symbol == code ? '' : symbol;
}
