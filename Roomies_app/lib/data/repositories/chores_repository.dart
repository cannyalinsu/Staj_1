import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/models/chore.dart';

/// Yazmalar yerelde hemen görünür; dönen Future sunucu onayını bekler.
abstract interface class ChoresRepository {
  Stream<List<Chore>> watchChores(String homeId);

  /// [since] sonrasında yapılan işler, yeniden eskiye.
  Stream<List<ChoreLog>> watchLog(String homeId, DateTime since);

  Future<void> add(
    String homeId,
    String userId, {
    required String title,
    required int everyDays,
    required String turn,
    required String due,
  });

  /// İşi tamamlar, sırayı [nextTurn] kişisine geçirir ve geçmişe yazar.
  Future<void> complete(
    String homeId,
    String userId,
    Chore chore, {
    required String nextTurn,
    required String nextDue,
  });

  /// [chore] tamamlanmadan önceki haliyle geri gelir.
  Future<void> undoComplete(String homeId, Chore chore);

  Future<void> delete(String homeId, Chore chore);
}

/// - `homes/{homeId}/chores/{id}`: title, everyDays, turn, due, round, ...
/// - `homes/{homeId}/choreLog/{choreId_round}`: choreId, title, doneBy, doneAt
class FirestoreChoresRepository implements ChoresRepository {
  FirestoreChoresRepository({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> _chores(String homeId) =>
      _db.collection('homes').doc(homeId).collection('chores');
  CollectionReference<Map<String, dynamic>> _log(String homeId) =>
      _db.collection('homes').doc(homeId).collection('choreLog');

  static String _logId(Chore chore) => '${chore.id}_${chore.round}';

  @override
  Stream<List<Chore>> watchChores(String homeId) =>
      _chores(homeId)
          .orderBy('createdAt')
          .snapshots(includeMetadataChanges: true)
          .map(
            (snapshot) => [
              for (final doc in snapshot.docs)
                Chore(
                  id: doc.id,
                  title: doc.data()['title'] as String? ?? '',
                  everyDays: (doc.data()['everyDays'] as num?)?.toInt() ?? 7,
                  turn: doc.data()['turn'] as String? ?? '',
                  due: doc.data()['due'] as String? ?? '2000-01-01',
                  round: (doc.data()['round'] as num?)?.toInt() ?? 0,
                  createdBy: doc.data()['createdBy'] as String? ?? '',
                  pending: doc.metadata.hasPendingWrites,
                ),
            ],
          );

  @override
  Stream<List<ChoreLog>> watchLog(String homeId, DateTime since) => _log(homeId)
      .where('doneAt', isGreaterThan: Timestamp.fromDate(since))
      .orderBy('doneAt', descending: true)
      .snapshots()
      .map(
        (snapshot) => [
          for (final doc in snapshot.docs)
            ChoreLog(
              id: doc.id,
              title: doc.data()['title'] as String? ?? '',
              doneBy: doc.data()['doneBy'] as String? ?? '',
              // Sunucu saati gelene kadar boştur.
              doneAt: (doc.data()['doneAt'] as Timestamp? ?? Timestamp.now())
                  .toDate(),
            ),
        ],
      );

  @override
  Future<void> add(
    String homeId,
    String userId, {
    required String title,
    required int everyDays,
    required String turn,
    required String due,
  }) => _chores(homeId).doc().set({
    'title': title,
    'everyDays': everyDays,
    'turn': turn,
    'due': due,
    'round': 0,
    'createdBy': userId,
    'createdAt': FieldValue.serverTimestamp(),
  });

  @override
  Future<void> complete(
    String homeId,
    String userId,
    Chore chore, {
    required String nextTurn,
    required String nextDue,
  }) =>
      (_db.batch()
            ..update(_chores(homeId).doc(chore.id), {
              'turn': nextTurn,
              'due': nextDue,
              'round': chore.round + 1,
            })
            ..set(_log(homeId).doc(_logId(chore)), {
              'choreId': chore.id,
              'title': chore.title,
              'doneBy': userId,
              'doneAt': FieldValue.serverTimestamp(),
            }))
          .commit();

  @override
  Future<void> undoComplete(String homeId, Chore chore) =>
      (_db.batch()
            ..update(_chores(homeId).doc(chore.id), {
              'turn': chore.turn,
              'due': chore.due,
              'round': chore.round + 2,
            })
            ..delete(_log(homeId).doc(_logId(chore))))
          .commit();

  @override
  Future<void> delete(String homeId, Chore chore) =>
      _chores(homeId).doc(chore.id).delete();
}
