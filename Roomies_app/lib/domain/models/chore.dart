/// Saatsiz gün (`2026-12-01`); saat dilimi farkından etkilenmez.
abstract final class Day {
  static String of(DateTime t) =>
      '${t.year.toString().padLeft(4, '0')}-'
      '${t.month.toString().padLeft(2, '0')}-'
      '${t.day.toString().padLeft(2, '0')}';

  static DateTime _utc(String day) => DateTime.parse('${day}T00:00:00Z');

  static String add(String day, int days) =>
      of(_utc(day).add(Duration(days: days)));

  /// [from] gününden [to] gününe kaç gün var; geçmişse negatif.
  static int between(String from, String to) =>
      _utc(to).difference(_utc(from)).inDays;
}

/// Sırayla yapılan, tekrar eden ev işi.
class Chore {
  const Chore({
    required this.id,
    required this.title,
    required this.everyDays,
    required this.turn,
    required this.due,
    required this.round,
    this.createdBy = '',
    this.pending = false,
  });

  final String id;
  final String title;
  final int everyDays;

  /// Sıradaki kişi. Evden ayrılmış olabilir.
  final String turn;

  /// Son gün ([Day]).
  final String due;

  /// Her değişiklikte bir artar; aynı turun iki kez tamamlanmasını önler.
  final int round;

  final String createdBy;

  /// Değişiklik henüz sunucuya ulaşmadı.
  final bool pending;
}

class ChoreLog {
  const ChoreLog({
    required this.id,
    required this.title,
    required this.doneBy,
    required this.doneAt,
  });

  final String id;
  final String title;
  final String doneBy;
  final DateTime doneAt;
}
