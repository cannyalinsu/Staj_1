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

const _shortWeekdays = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];

/// Hatırlatıcı zamanı: "Bugün 14:00", "Yarın 09:30", "Cum 28 Kas 14:00".
String formatReminder(DateTime at, {DateTime? now}) {
  now ??= DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  final time = '${two(at.hour)}:${two(at.minute)}';
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(at.year, at.month, at.day);
  final diff = day.difference(today).inDays;
  if (diff == 0) return 'Bugün $time';
  if (diff == 1) return 'Yarın $time';
  final base = '${_shortWeekdays[at.weekday - 1]} ${at.day} ${_months[at.month - 1]}';
  return at.year == now.year ? '$base $time' : '$base ${at.year} $time';
}
