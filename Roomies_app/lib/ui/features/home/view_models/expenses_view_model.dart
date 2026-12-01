import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../../../data/repositories/expenses_repository.dart';
import '../../../../domain/models/expense.dart';
import '../../../../domain/money.dart';
import 'write_tracker.dart';

enum AddExpenseError { title, amount, shares }

/// Masraflar ve kim kime borçlu.
class ExpensesViewModel extends ChangeNotifier implements PendingSource {
  ExpensesViewModel({
    required this._expenses,
    required this._homeId,
    required this._userId,
  }) {
    _sub = _expenses
        .watchExpenses(_homeId)
        .listen(
          _onExpenses,
          onError: (Object e) {
            debugPrint('Masraf hatası: $e');
            _loadError = 'Masraflar yüklenemedi. Uygulamayı yeniden aç.';
            notifyListeners();
          },
        );
  }

  static const maxTitle = 60;

  final ExpensesRepository _expenses;
  final String _homeId;
  final String _userId;
  late final StreamSubscription<List<Expense>> _sub;

  /// Başkasının eklediği, beni ilgilendiren kayıt.
  void Function(Expense expense)? onRemoteExpense;

  List<Expense> _all = const [];
  List<Expense> get expenses => _all;

  Map<String, int> _balances = const {};
  List<Debt> _debts = const [];
  List<Debt> get debts => _debts;

  /// Artı: alacağım var, eksi: borcum var.
  int get myBalance => _balances[_userId] ?? 0;

  bool _loaded = false;
  bool get loaded => _loaded;

  late final _writes = WriteTracker(
    errorText:
        'Son değişiklik kaydedilemedi. Başkası senden önce yapmış olabilir.',
    onChange: notifyListeners,
  );

  @override
  int get pendingCount =>
      max(_writes.inFlight, _all.where((e) => e.pending).length);

  String? _loadError;
  String? get error => _writes.error ?? _loadError;

  void _onExpenses(List<Expense> expenses) {
    final news = <Expense>[];
    if (_loaded) {
      final known = {for (final e in _all) e.id};
      for (final e in expenses) {
        if (!known.contains(e.id) &&
            e.createdBy != _userId &&
            (e.paidBy == _userId || e.shares.contains(_userId))) {
          news.add(e);
        }
      }
    }
    _all = expenses;
    _balances = Ledger.balances(expenses);
    _debts = Ledger.simplify(_balances);
    _loaded = true;
    _loadError = null;
    notifyListeners();
    for (final e in news) {
      onRemoteExpense?.call(e);
    }
  }

  /// Hata yoksa ekler ve `null` döner.
  AddExpenseError? add({
    required String title,
    required String amount,
    required String paidBy,
    required List<String> shares,
  }) {
    final clean = title.trim();
    if (clean.isEmpty) return AddExpenseError.title;
    final kurus = Money.parse(amount);
    if (kurus == null) return AddExpenseError.amount;
    if (shares.isEmpty) return AddExpenseError.shares;
    _writes.run(
      _expenses.add(
        _homeId,
        _userId,
        kind: ExpenseKind.expense,
        title: clean,
        amount: kurus,
        paidBy: paidBy,
        shares: shares,
      ),
    );
    return null;
  }

  /// Borcu yalnızca taraflarından biri kapatabilir.
  bool canSettle(Debt debt) => debt.from == _userId || debt.to == _userId;

  /// Kimlik sırayla verilir: iki taraf aynı anda kapatırsa ikincisi reddedilir.
  void settle(Debt debt) {
    final prefix = 'pay_${debt.from}_${debt.to}_';
    var next = 0;
    for (final e in _all) {
      if (!e.id.startsWith(prefix)) continue;
      final n = int.tryParse(e.id.substring(prefix.length)) ?? -1;
      next = max(next, n + 1);
    }
    _writes.run(
      _expenses.add(
        _homeId,
        _userId,
        id: '$prefix$next',
        kind: ExpenseKind.payment,
        title: 'Ödeme',
        amount: debt.amount,
        paidBy: debt.from,
        shares: [debt.to],
      ),
    );
  }

  bool canDelete(Expense e) => e.createdBy == _userId || e.paidBy == _userId;

  void delete(Expense e) => _writes.run(_expenses.delete(_homeId, e));

  @override
  void dispose() {
    _writes.dispose();
    _sub.cancel();
    super.dispose();
  }
}
