import 'calendar.dart';
import 'models/company.dart' show BookType;
import 'models/document.dart';

/// Telefonun kendiliğinden göstereceği bir hatırlatma.
class Reminder {
  const Reminder(this.id, this.at, this.title, this.body);

  /// Aynı hatırlatma her kurulumda aynı numarayı alır (yyyymmdd·10 + tür).
  final int id;
  final DateTime at;
  final String title;
  final String body;

  @override
  String toString() => '$id|${at.toIso8601String()}|$title|$body';
}

/// Sayılar kurulduğu andaki durumdur; uygulama açıldıkça yeniden kurulur. Bundan uzak bir günde
/// sayı eskimiş olur, o yüzden yalnız genel cümle yazılır.
const _freshDays = 7;

/// Mükellef: ay sonundan 3 gün önce ve ayın son günü, gönderilmemiş belge hatırlatması.
/// Müşavir: KDV son gününden 5 gün ve 1 gün önce, onay bekleyen belgesi olan firma sayısı.
/// Saat 10.00; geçmişte kalanlar atlanır. [now] ile [days] gün sonrası arası döner.
List<Reminder> reminders({required DateTime now, required bool advisor, required List<Doc> docs, int days = 62}) {
  final end = now.add(Duration(days: days));
  final out = <Reminder>[];
  bool fresh(DateTime at) => at.difference(now).inDays < _freshDays;
  void add(DateTime day, int kind, String title, String body) {
    final at = DateTime(day.year, day.month, day.day, 10);
    if (!at.isAfter(now) || at.isAfter(end)) return;
    out.add(Reminder((day.year * 10000 + day.month * 100 + day.day) * 10 + kind, at, title, body));
  }

  if (advisor) {
    final waiting = docs.where((d) => d.status.inQueue).toList();
    final firms = {for (final d in waiting) d.companyId}.length;
    // KDV son günü bütün defter türlerinde aynı (izleyen ayın 28'i, iş gününe kayar).
    final kdv = deadlines(now, BookType.balance, days: days + 6).where((d) => d.title.startsWith('KDV'));
    for (final d in kdv) {
      for (final (before, kind) in [(5, 1), (1, 2)]) {
        final day = d.date.subtract(Duration(days: before));
        final left = before == 1 ? 'Yarın KDV beyanının son günü' : 'KDV beyanına $before gün kaldı';
        final at = DateTime(day.year, day.month, day.day, 10);
        final body = !fresh(at)
            ? '${d.detail} dönemi. Onay bekleyen belgeleri kontrol edin.'
            : firms == 0
            ? '${d.detail} dönemi. Kuyrukta onay bekleyen belge yok.'
            : '$firms firmada ${waiting.length} belge onay bekliyor.';
        add(day, kind, left, body);
      }
    }
  } else {
    final drafts = docs.where((d) => d.status == DocStatus.draft).length;
    final asked = docs.where((d) => d.status == DocStatus.question || d.status == DocStatus.rejected).length;
    for (var m = DateTime(now.year, now.month); !m.isAfter(end); m = DateTime(m.year, m.month + 1)) {
      final last = DateTime(m.year, m.month + 1, 0);
      for (final (day, kind, title) in [(last.subtract(const Duration(days: 3)), 3, 'Ay bitiyor'), (last, 4, 'Bugün ayın son günü')]) {
        final at = DateTime(day.year, day.month, day.day, 10);
        final parts = [
          if (fresh(at) && drafts > 0) '$drafts belge gönderilmedi',
          if (fresh(at) && asked > 0) '$asked belgede müşavirin notu var',
        ];
        final body = parts.isEmpty ? 'Bu ayın fiş ve faturalarını müşavirine gönderdin mi?' : '${parts.join(', ')}.';
        add(day, kind, title, body);
      }
    }
  }
  return out..sort((a, b) => a.at.compareTo(b.at));
}
