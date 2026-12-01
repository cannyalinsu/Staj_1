import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/models/expense.dart';

/// Yazmalar yerelde hemen görünür; dönen Future sunucu onayını bekler.
abstract interface class ExpensesRepository {
  /// Bütün masraf ve ödemeler, yeniden eskiye.
  Stream<List<Expense>> watchExpenses(String homeId);

  /// [id] verilirse ve o kayıt zaten varsa sunucu reddeder.
  Future<void> add(
    String homeId,
    String userId, {
    String? id,
    required ExpenseKind kind,
    required String title,
    required int amount,
    required String paidBy,
    required List<String> shares,
  });

  Future<void> delete(String homeId, Expense expense);
}

/// `homes/{homeId}/expenses/{id}`
class FirestoreExpensesRepository implements ExpensesRepository {
  FirestoreExpensesRepository({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> _expenses(String homeId) =>
      _db.collection('homes').doc(homeId).collection('expenses');

  @override
  Stream<List<Expense>> watchExpenses(String homeId) => _expenses(homeId)
      .orderBy('createdAt', descending: true)
      .snapshots(includeMetadataChanges: true)
      .map(
        (snapshot) =>
            [for (final doc in snapshot.docs) _toExpense(doc)].nonNulls
                .toList(),
      );

  @override
  Future<void> add(
    String homeId,
    String userId, {
    String? id,
    required ExpenseKind kind,
    required String title,
    required int amount,
    required String paidBy,
    required List<String> shares,
  }) => _expenses(homeId).doc(id).set({
    'kind': kind.name,
    'title': title,
    'amount': amount,
    'paidBy': paidBy,
    'shares': shares,
    'createdBy': userId,
    'createdAt': FieldValue.serverTimestamp(),
  });

  @override
  Future<void> delete(String homeId, Expense expense) =>
      _expenses(homeId).doc(expense.id).delete();

  static Expense? _toExpense(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    final kind = ExpenseKind.values.asNameMap()[data['kind']];
    if (kind == null) return null;
    return Expense(
      id: doc.id,
      kind: kind,
      title: data['title'] as String? ?? '',
      amount: (data['amount'] as num?)?.toInt() ?? 0,
      paidBy: data['paidBy'] as String? ?? '',
      shares: List<String>.from(data['shares'] as List? ?? const []),
      createdBy: data['createdBy'] as String? ?? '',
      // Sunucu saati gelene kadar boştur.
      createdAt: (data['createdAt'] as Timestamp? ?? Timestamp.now()).toDate(),
      pending: doc.metadata.hasPendingWrites,
    );
  }
}
