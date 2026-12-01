import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/models/list_item.dart';

/// Yazmalar yerelde hemen görünür; dönen Future sunucu onayını bekler.
/// Çevrimdışıyken bekletme, yalnızca hatayı dinle.
abstract interface class ItemsRepository {
  /// Evin bütün maddeleri, eskiden yeniye.
  Stream<List<ListItem>> watchItems(String homeId);

  Future<void> add(String homeId, String userId, ListKind list, String text);

  /// [doneBy] `null` ise işaret kalkar.
  Future<void> setDone(String homeId, ListItem item, String? doneBy);

  Future<void> delete(String homeId, List<ListItem> items);
}

/// `homes/{homeId}/items/{id}`: list, text, createdBy, createdAt, doneBy
class FirestoreItemsRepository implements ItemsRepository {
  FirestoreItemsRepository({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  /// Firestore toplu yazma sınırının altında kalır.
  static const _batchSize = 400;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> _items(String homeId) =>
      _db.collection('homes').doc(homeId).collection('items');

  @override
  Stream<List<ListItem>> watchItems(String homeId) =>
      _items(homeId)
          .orderBy('createdAt')
          .snapshots(includeMetadataChanges: true)
          .map((snapshot) {
            final items = <ListItem>[];
            for (final doc in snapshot.docs) {
              final item = _toItem(doc);
              if (item != null) items.add(item);
            }
            return items;
          });

  @override
  Future<void> add(String homeId, String userId, ListKind list, String text) =>
      _items(homeId).doc().set({
        'list': list.name,
        'text': text,
        'createdBy': userId,
        'createdAt': FieldValue.serverTimestamp(),
        'doneBy': null,
      });

  @override
  Future<void> setDone(String homeId, ListItem item, String? doneBy) =>
      _items(homeId).doc(item.id).update({'doneBy': doneBy});

  @override
  Future<void> delete(String homeId, List<ListItem> items) async {
    final writes = <Future<void>>[];
    for (var i = 0; i < items.length; i += _batchSize) {
      final batch = _db.batch();
      for (final item in items.skip(i).take(_batchSize)) {
        batch.delete(_items(homeId).doc(item.id));
      }
      writes.add(batch.commit());
    }
    await Future.wait(writes);
  }

  static ListItem? _toItem(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    final list = ListKind.values.asNameMap()[data['list']];
    if (list == null) return null;
    // Sunucu saati gelene kadar boştur.
    final created = data['createdAt'] as Timestamp? ?? Timestamp.now();
    return ListItem(
      id: doc.id,
      list: list,
      text: data['text'] as String? ?? '',
      createdBy: data['createdBy'] as String? ?? '',
      createdAt: created.toDate(),
      doneBy: data['doneBy'] as String?,
      pending: doc.metadata.hasPendingWrites,
    );
  }
}
