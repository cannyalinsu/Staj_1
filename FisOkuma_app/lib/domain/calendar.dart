import 'models/company.dart';

/// Vergi takviminde bir son gün.
class Deadline {
  const Deadline(this.date, this.title, this.detail);
  final DateTime date;
  final String title;
  final String detail;
}

const monthNames = ['Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran', 'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık'];

/// Hafta sonuna düşen son gün izleyen pazartesiye kayar (resmî tatiller hesaba katılmaz).
DateTime workday(DateTime d) => switch (d.weekday) {
  DateTime.saturday => d.add(const Duration(days: 2)),
  DateTime.sunday => d.add(const Duration(days: 1)),
  _ => d,
};

/// [from] gününden sonraki [days] gün içindeki beyan ve bildirim son günleri.
/// Kurallar: KDV izleyen ayın 28'i, muhtasar 26'sı, Ba-Bs ay sonu, geçici vergi 17 Mayıs/Ağustos/Kasım,
/// yıllık gelir vergisi Mart sonu, kurumlar vergisi Nisan sonu. Uzatmalar ayrıca izlenmeli.
List<Deadline> deadlines(DateTime from, BookType book, {int days = 120}) {
  final start = DateTime(from.year, from.month, from.day);
  final end = start.add(Duration(days: days));
  final out = <Deadline>[];
  for (var p = DateTime(from.year, from.month - 2); p.isBefore(end); p = DateTime(p.year, p.month + 1)) {
    final period = '${monthNames[p.month - 1]} ${p.year}';
    final next = DateTime(p.year, p.month + 1);
    out.add(Deadline(workday(DateTime(next.year, next.month, 26)), 'Muhtasar ve prim hizmet', '$period · stopaj ya da personel varsa'));
    out.add(Deadline(workday(DateTime(next.year, next.month, 28)), 'KDV beyannamesi ve ödemesi', period));
    if (book != BookType.freelance) {
      out.add(Deadline(workday(DateTime(next.year, next.month + 1, 0)), 'Form Ba-Bs', '$period · sınır teyit edilmeli'));
    }
  }
  for (var y = from.year - 1; y <= end.year; y++) {
    out.add(Deadline(workday(DateTime(y, 5, 17)), 'Geçici vergi', '$y Ocak–Mart'));
    out.add(Deadline(workday(DateTime(y, 8, 17)), 'Geçici vergi', '$y Nisan–Haziran'));
    out.add(Deadline(workday(DateTime(y, 11, 17)), 'Geçici vergi', '$y Temmuz–Eylül'));
    if (book == BookType.balance) {
      out.add(Deadline(workday(DateTime(y, 4, 30)), 'Yıllık kurumlar/gelir vergisi', '${y - 1} yılı'));
    } else {
      out.add(Deadline(workday(DateTime(y, 3, 31)), 'Yıllık gelir vergisi', '${y - 1} yılı'));
    }
  }
  return out.where((d) => !d.date.isBefore(start) && !d.date.isAfter(end)).toList()
    ..sort((a, b) => a.date.compareTo(b.date));
}
