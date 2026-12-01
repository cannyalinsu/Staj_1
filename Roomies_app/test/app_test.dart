import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:roomies/app.dart';
import 'package:roomies/data/repositories/auth_repository.dart';
import 'package:roomies/data/repositories/home_repository.dart';
import 'package:roomies/data/repositories/items_repository.dart';
import 'package:roomies/domain/invite_code.dart';
import 'package:roomies/domain/models/app_user.dart';
import 'package:roomies/domain/models/home.dart';
import 'package:roomies/domain/models/list_item.dart';

class FakeAuth implements AuthRepository {
  final _users = StreamController<AppUser?>();
  bool fail = false;

  void emit(AppUser? user) => _users.add(user);

  @override
  Stream<AppUser?> watchUser() => _users.stream;

  @override
  Future<bool> signInWithGoogle() async {
    if (fail) throw Exception('ağ yok');
    emit(const AppUser(id: 'u1', name: 'Can Deneme'));
    return true;
  }

  @override
  Future<void> signOut() async => emit(null);
}

class FakeHomes implements HomeRepository {
  static const code = 'ABC234';
  final _homes = StreamController<Home?>.broadcast();
  Home? current;

  void _set(Home? home) {
    current = home;
    _homes.add(home);
  }

  @override
  Stream<Home?> watchHome(String userId) async* {
    yield current;
    yield* _homes.stream;
  }

  Home _home(String name, List<AppUser> users) => Home(
    id: 'h1',
    name: name,
    inviteCode: code,
    members: [
      for (final (i, u) in users.indexed)
        Member(id: u.id, name: u.name, color: i),
    ],
  );

  @override
  Future<void> createHome(AppUser user, String name) async =>
      _set(_home(name, [user]));

  @override
  Future<void> joinHome(AppUser user, String input) async {
    if (input != code) throw const InviteNotFound();
    _set(
      _home('Moda', [const AppUser(id: 'u2', name: 'Ece Uzunisimli'), user]),
    );
  }

  @override
  Future<void> leaveHome(AppUser user, Home home) async => _set(null);
}

class FakeItems implements ItemsRepository {
  final _stream = StreamController<List<ListItem>>.broadcast();
  List<ListItem> items = [];
  bool fail = false;
  int _next = 0;

  void _emit() => _stream.add(List.of(items));

  @override
  Stream<List<ListItem>> watchItems(String homeId) async* {
    yield List.of(items);
    yield* _stream.stream;
  }

  @override
  Future<void> add(
    String homeId,
    String userId,
    ListKind list,
    String text,
  ) async {
    if (fail) throw Exception('izin yok');
    items.add(
      ListItem(
        id: 'i${_next++}',
        list: list,
        text: text,
        createdBy: userId,
        createdAt: DateTime(2026),
      ),
    );
    _emit();
  }

  @override
  Future<void> setDone(String homeId, ListItem item, String? doneBy) async {
    items = [
      for (final i in items)
        i.id != item.id
            ? i
            : ListItem(
                id: i.id,
                list: i.list,
                text: i.text,
                createdBy: i.createdBy,
                createdAt: i.createdAt,
                doneBy: doneBy,
              ),
    ];
    _emit();
  }

  @override
  Future<void> delete(String homeId, List<ListItem> gone) async {
    final ids = {for (final i in gone) i.id};
    items = items.where((i) => !ids.contains(i.id)).toList();
    _emit();
  }
}

void main() {
  late FakeAuth auth;
  late FakeItems items;
  late FakeHomes homes;

  Future<void> start(WidgetTester tester, {AppUser? user}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    auth = FakeAuth();
    homes = FakeHomes();
    items = FakeItems();
    await tester.pumpWidget(RoomiesApp(auth: auth, homes: homes, items: items));
    auth.emit(user);
    await tester.pumpAndSettle();
  }

  const me = AppUser(id: 'u1', name: 'Can Deneme');

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  testWidgets('giriş, ev kurma, davet kodu ve ayrılma', (tester) async {
    await start(tester);
    await tapText(tester, 'Google ile giriş yap');
    await tester.enterText(find.byType(TextField).last, '  Bizim Ev ');
    await tapText(tester, 'Evi kur');
    expect(find.bySemanticsLabel('Bizim Ev'), findsOneWidget);
    expect(find.text(FakeHomes.code), findsOneWidget);
    expect(find.text('Sen'), findsOneWidget);

    await tester.tap(find.byTooltip('Menü'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Evden ayrıl');
    expect(find.textContaining('kalıcı olarak silinir'), findsOneWidget);
    await tapText(tester, 'Ayrıl');
    expect(find.text('Yeni ev kur'), findsOneWidget);
  });

  testWidgets('giriş hatası gösterilir', (tester) async {
    await start(tester);
    auth.fail = true;
    await tapText(tester, 'Google ile giriş yap');
    expect(find.textContaining('Giriş yapılamadı'), findsOneWidget);
  });

  testWidgets('kodla katılma: kısa, yanlış, doğru', (tester) async {
    await start(tester, user: me);
    final field = find.byType(TextField).first;
    await tester.enterText(field, 'AB');
    await tapText(tester, 'Eve katıl');
    expect(find.textContaining('6 karakter'), findsOneWidget);
    await tester.enterText(field, 'ZZZZZZ');
    await tapText(tester, 'Eve katıl');
    expect(find.textContaining('bulunamadı'), findsOneWidget);
    await tester.enterText(field, 'abc 234');
    await tapText(tester, 'Eve katıl');
    expect(find.text('Ece'), findsOneWidget);
    expect(find.text('Sen'), findsOneWidget);
  });

  testWidgets('ortak liste: ekle, işaretle, temizle, sil', (tester) async {
    await start(tester, user: me);
    await homes.joinHome(me, FakeHomes.code);
    await tester.pumpAndSettle();
    expect(find.textContaining('tam takır'), findsOneWidget);

    Future<void> add(String text) async {
      await tester.enterText(find.byType(TextField).first, text);
      await tester.tap(find.byTooltip('Alışverişe ekle'));
      await tester.pumpAndSettle();
    }

    await add('   ');
    expect(items.items, isEmpty);
    await add(' Süt ');
    expect(find.text('Süt'), findsOneWidget);
    expect(find.text('Sen ekledin'), findsOneWidget);

    // Diğer telefondan gelen madde.
    await items.add('h1', 'u2', ListKind.shopping, 'Ekmek');
    await items.add('h1', 'giden', ListKind.todo, 'Fatura');
    await tester.pumpAndSettle();
    expect(find.text('Ece ekledi'), findsOneWidget);
    expect(find.text('Eski ev arkadaşı ekledi'), findsOneWidget);

    await tapText(tester, 'Ekmek');
    expect(find.text('Sen aldın'), findsOneWidget);
    await tapText(tester, 'Alınanları temizle');
    expect(find.text('Ekmek'), findsNothing);
    await tester.tap(find.byTooltip('Süt: sil'));
    await tester.pumpAndSettle();
    expect(find.text('Süt'), findsNothing);
    expect(find.text('Fatura'), findsOneWidget);

    items.fail = true;
    await add('Peynir');
    expect(find.textContaining('kaydedilemedi'), findsOneWidget);

    await tapText(tester, 'Çağır');
    expect(find.text(FakeHomes.code), findsOneWidget);
  });

  testWidgets('boş ev adı kabul edilmez', (tester) async {
    await start(tester, user: me);
    await tapText(tester, 'Evi kur');
    expect(find.text('Evine bir ad ver.'), findsOneWidget);
  });

  testWidgets('büyük yazı ve uzun isimde taşma yok', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await start(tester, user: me);
    await tester.enterText(
      find.byType(TextField).last,
      'Kadıköyünuzunisimliöğrencievi',
    );
    await tapText(tester, 'Evi kur');
    await items.add('h1', 'u1', ListKind.todo, 'x' * 80);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  test('davet kodu', () {
    for (var i = 0; i < 200; i++) {
      final code = InviteCode.generate();
      expect(InviteCode.parse(InviteCode.toQr(code)), code);
    }
    expect(InviteCode.parse('abc-234'), 'ABC234');
    expect(InviteCode.parse('ABC10O'), isNull);
    expect(InviteCode.parse('https://x.com'), isNull);
  });
}
