import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/invite_code.dart';
import '../../domain/models/app_user.dart';
import '../../domain/models/home.dart';

/// Davet kodu hiçbir eve ait değil.
class InviteNotFound implements Exception {
  const InviteNotFound();
}

abstract interface class HomeRepository {
  /// Kullanıcının evi; evi yoksa `null`.
  Stream<Home?> watchHome(String userId);

  Future<void> createHome(AppUser user, String name);

  /// Kod yanlışsa [InviteNotFound] atar.
  Future<void> joinHome(AppUser user, String code);

  Future<void> leaveHome(AppUser user, Home home);
}

/// Veri düzeni:
/// - `users/{uid}`: homeId
/// - `homes/{homeId}`: name, inviteCode, memberIds, members{uid: {name, color}}
/// - `invites/{kod}`: homeId (koddan eve ulaşmak için)
///
/// Yazmalar transaction: çevrimdışıyken sıraya girmez, hata verir.
class FirestoreHomeRepository implements HomeRepository {
  FirestoreHomeRepository({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  static const _colors = 6;

  /// İnternet yoksa kullanıcı uzun beklemesin.
  static const _timeout = Duration(seconds: 10);

  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> _user(String id) =>
      _db.collection('users').doc(id);
  DocumentReference<Map<String, dynamic>> _home(String id) =>
      _db.collection('homes').doc(id);
  DocumentReference<Map<String, dynamic>> _invite(String code) =>
      _db.collection('invites').doc(code);

  @override
  Stream<Home?> watchHome(String userId) {
    StreamSubscription<Object?>? userSub;
    StreamSubscription<Object?>? homeSub;
    String? homeId;
    late final StreamController<Home?> out;

    void listenHome(String id) {
      homeSub = _home(id).snapshots().listen(
        (doc) {
          if (doc.exists) {
            out.add(_toHome(doc));
          } else if (!doc.metadata.isFromCache) {
            out.add(null);
          }
        },
        // Evden ayrılınca okuma izni biter; hata değil, "evi yok" demektir.
        onError: (Object e, StackTrace s) {
          homeId = null;
          if (e is FirebaseException && e.code == 'permission-denied') {
            out.add(null);
          } else {
            out.addError(e, s);
          }
        },
      );
    }

    out = StreamController<Home?>(
      onListen: () {
        userSub = _user(userId).snapshots().listen((doc) {
          // Önbellekte olmaması evi yok demek değil; sunucuyu bekle.
          if (!doc.exists && doc.metadata.isFromCache) return;
          final id = doc.data()?['homeId'] as String?;
          if (id != null && id == homeId) return;
          homeId = id;
          homeSub?.cancel();
          homeSub = null;
          if (id == null) {
            out.add(null);
          } else {
            listenHome(id);
          }
        }, onError: out.addError);
      },
      onCancel: () async {
        await userSub?.cancel();
        await homeSub?.cancel();
      },
    );
    return out.stream;
  }

  @override
  Future<void> createHome(AppUser user, String name) async {
    final home = _home(_db.collection('homes').doc().id);
    final code = InviteCode.generate();
    await _db.runTransaction((tx) async {
      tx.set(home, {
        'name': name,
        'inviteCode': code,
        'createdBy': user.id,
        'createdAt': FieldValue.serverTimestamp(),
        'memberIds': [user.id],
        'members': {
          user.id: {'name': _short(user.name), 'color': 0},
        },
      });
      tx.set(_invite(code), {'homeId': home.id});
      tx.set(_user(user.id), {'homeId': home.id});
    }, timeout: _timeout);
  }

  @override
  Future<void> joinHome(AppUser user, String code) async {
    await _db.runTransaction((tx) async {
      final invite = await tx.get(_invite(code));
      final homeId = invite.data()?['homeId'] as String?;
      if (homeId == null) throw const InviteNotFound();
      // Üye olmadan ev okunamaz; çakışan renkleri [_toHome] çözer.
      tx.update(_home(homeId), {
        'memberIds': FieldValue.arrayUnion([user.id]),
        'members.${user.id}': {
          'name': _short(user.name),
          'color': user.id.codeUnits.fold(0, (a, b) => a + b) % _colors,
        },
        'joinCode': code,
      });
      tx.set(_user(user.id), {'homeId': homeId});
    }, timeout: _timeout);
  }

  @override
  Future<void> leaveHome(AppUser user, Home home) async {
    if (home.members.length <= 1) {
      for (final name in const ['items', 'chores', 'choreLog', 'expenses']) {
        await _deleteAll(home.id, name);
      }
    }
    await _db.runTransaction((tx) async {
      final doc = await tx.get(_home(home.id));
      final ids = List<String>.from(doc.data()?['memberIds'] as List? ?? []);
      if (ids.length <= 1) {
        tx.delete(_invite(home.inviteCode));
        tx.delete(_home(home.id));
      } else {
        tx.update(_home(home.id), {
          'memberIds': FieldValue.arrayRemove([user.id]),
          'members.${user.id}': FieldValue.delete(),
        });
      }
      tx.set(_user(user.id), {'homeId': null});
    }, timeout: _timeout);
  }

  /// Ev silinince alt koleksiyon kendiliğinden silinmez.
  Future<void> _deleteAll(String homeId, String collection) async {
    final items = await _home(homeId)
        .collection(collection)
        .get(const GetOptions(source: Source.server));
    for (var i = 0; i < items.docs.length; i += 400) {
      final batch = _db.batch();
      for (final doc in items.docs.skip(i).take(400)) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    }
  }

  static String _short(String name) =>
      name.length <= 40 ? name : name.substring(0, 40);

  static Home _toHome(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data()!;
    final raw = Map<String, dynamic>.from(data['members'] as Map? ?? {});
    final members = <Member>[];
    final used = <int>{};
    for (final id in List<String>.from(data['memberIds'] as List? ?? [])) {
      final m = raw[id] as Map?;
      if (m == null) continue;
      var color = ((m['color'] as num?)?.toInt() ?? 0) % _colors;
      for (var i = 0; i < _colors && used.contains(color); i++) {
        color = (color + 1) % _colors;
      }
      used.add(color);
      members.add(
        Member(id: id, name: m['name'] as String? ?? '?', color: color),
      );
    }
    return Home(
      id: doc.id,
      name: data['name'] as String? ?? '',
      inviteCode: data['inviteCode'] as String? ?? '',
      members: members,
    );
  }
}
