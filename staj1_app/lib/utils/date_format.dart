const _months = [
  'Oca', 'Şub', 'Mar', 'Nis', 'May', 'Haz',
  'Tem', 'Ağu', 'Eyl', 'Eki', 'Kas', 'Ara',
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
