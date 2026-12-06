const _months = ['Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran', 'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık'];
const _monthsUp = ['OCAK', 'ŞUBAT', 'MART', 'NİSAN', 'MAYIS', 'HAZİRAN', 'TEMMUZ', 'AĞUSTOS', 'EYLÜL', 'EKİM', 'KASIM', 'ARALIK'];
const _daysUp = ['PAZARTESİ', 'SALI', 'ÇARŞAMBA', 'PERŞEMBE', 'CUMA', 'CUMARTESİ', 'PAZAR'];

String monthName(int m) => _months[m - 1];

/// "Aralık 2026"
String monthYear(DateTime d) => '${monthName(d.month)} ${d.year}';

/// "3 ARALIK PERŞEMBE"
String dayHeader(DateTime d) => '${d.day} ${_monthsUp[d.month - 1]} ${_daysUp[d.weekday - 1]}';

/// "3 Ara"
String shortDay(DateTime d) => '${d.day} ${monthName(d.month).substring(0, 3)}';

/// "03.12.2026"
String dotDate(DateTime d) => '${_pad(d.day)}.${_pad(d.month)}.${d.year}';

String _pad(int v) => v.toString().padLeft(2, '0');

/// Türkçe büyük harf (i → İ).
String upTr(String s) => s.replaceAll('i', 'İ').replaceAll('ı', 'I').toUpperCase();
