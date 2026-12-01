/// Ortak masraf veya ödeme. Ödeme, tek kişiye paylaştırılmış masraftır:
/// Ece Can'a 100 verdiyse `paidBy: Ece, shares: [Can]`.
enum ExpenseKind { expense, payment }

class Expense {
  const Expense({
    required this.id,
    required this.kind,
    required this.title,
    required this.amount,
    required this.paidBy,
    required this.shares,
    required this.createdBy,
    required this.createdAt,
    this.pending = false,
  });

  final String id;
  final ExpenseKind kind;
  final String title;

  /// Kuruş.
  final int amount;
  final String paidBy;

  /// Masrafı paylaşanlar (ödeyen dahil olabilir).
  final List<String> shares;
  final String createdBy;
  final DateTime createdAt;

  /// Değişiklik henüz sunucuya ulaşmadı.
  final bool pending;

  /// Kişinin payı. Bölünmeyen kuruşlar baştakilere birer birer yazılır.
  int shareOf(String userId) {
    final at = shares.indexOf(userId);
    if (at < 0) return 0;
    return amount ~/ shares.length + (at < amount % shares.length ? 1 : 0);
  }
}

class Debt {
  const Debt({required this.from, required this.to, required this.amount});

  final String from;
  final String to;
  final int amount;
}

/// Masraflardan kim kime borçlu hesabı.
abstract final class Ledger {
  /// Artı: alacaklı, eksi: borçlu. Toplamı her zaman sıfırdır.
  static Map<String, int> balances(List<Expense> expenses) {
    final net = <String, int>{};
    for (final e in expenses) {
      if (e.shares.isEmpty) continue;
      net[e.paidBy] = (net[e.paidBy] ?? 0) + e.amount;
      for (final id in e.shares) {
        net[id] = (net[id] ?? 0) - e.shareOf(id);
      }
    }
    net.removeWhere((_, value) => value == 0);
    return net;
  }

  /// En büyük borçluyu en büyük alacaklıyla eşleştirir; en çok n-1 ödeme.
  static List<Debt> simplify(Map<String, int> balances) {
    // Eşitlikte kimliğe göre: her telefonda aynı sonuç çıkar.
    final rest = balances.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    final net = {for (final e in rest) e.key: e.value};
    final debts = <Debt>[];
    while (true) {
      String? from, to;
      for (final id in net.keys) {
        if (net[id]! < (from == null ? 0 : net[from]!)) from = id;
        if (net[id]! > (to == null ? 0 : net[to]!)) to = id;
      }
      if (from == null || to == null) return debts;
      final amount = -net[from]! < net[to]! ? -net[from]! : net[to]!;
      net[from] = net[from]! + amount;
      net[to] = net[to]! - amount;
      debts.add(Debt(from: from, to: to, amount: amount));
    }
  }
}
