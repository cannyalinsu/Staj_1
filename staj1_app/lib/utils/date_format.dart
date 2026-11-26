const _months = [
  'Oca',
  'Şub',
  'Mar',
  'Nis',
  'May',
  'Haz',
  'Tem',
  'Ağu',
  'Eyl',
  'Eki',
  'Kas',
  'Ara',
];

/// Not listesinde gösterilecek kısa tarih.
///
/// Bugün: "14:05", bu yıl: "26 Kas", daha eski: "26 Kas 2025".
String formatNoteDate(DateTime date, {DateTime? now}) {
  now ??= DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');

  final isToday =
      date.year == now.year && date.month == now.month && date.day == now.day;
  if (isToday) return '${two(date.hour)}:${two(date.minute)}';

  final dayMonth = '${date.day} ${_months[date.month - 1]}';
  return date.year == now.year ? dayMonth : '$dayMonth ${date.year}';
}

const _longMonths = [
  'Ocak',
  'Şubat',
  'Mart',
  'Nisan',
  'Mayıs',
  'Haziran',
  'Temmuz',
  'Ağustos',
  'Eylül',
  'Ekim',
  'Kasım',
  'Aralık',
];
const _weekdays = [
  'Pazartesi',
  'Salı',
  'Çarşamba',
  'Perşembe',
  'Cuma',
  'Cumartesi',
  'Pazar',
];

/// Başlık üstündeki tarih satırı: "PERŞEMBE, 27 KASIM".
String formatLongDate(DateTime date) =>
    '${_weekdays[date.weekday - 1]}, ${date.day} ${_longMonths[date.month - 1]}'
        .toUpperCaseTr();

extension on String {
  /// Türkçe büyük harf: "i" → "İ" (Dart'ın toUpperCase'i "I" yapar).
  String toUpperCaseTr() => replaceAll('i', 'İ').toUpperCase();
}
