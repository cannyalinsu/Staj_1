import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:roomies/app.dart';
import 'package:roomies/data/repositories/auth_repository.dart';
import 'package:roomies/data/repositories/chores_repository.dart';
import 'package:roomies/data/repositories/expenses_repository.dart';
import 'package:roomies/data/repositories/home_repository.dart';
import 'package:roomies/data/repositories/items_repository.dart';
import 'package:roomies/data/services/connectivity_service.dart';
import 'package:roomies/data/services/notification_service.dart';
import 'package:roomies/domain/invite_code.dart';
import 'package:roomies/domain/models/app_user.dart';
import 'package:roomies/domain/models/chore.dart';
import 'package:roomies/domain/models/expense.dart';
import 'package:roomies/domain/models/home.dart';
import 'package:roomies/domain/models/list_item.dart';
import 'package:roomies/domain/money.dart';
import 'package:roomies/ui/core/themes/app_theme.dart';
import 'package:roomies/ui/features/home/view_models/home_alerts.dart';
import 'package:roomies/ui/features/home/view_models/sync_view_model.dart';
import 'package:roomies/ui/features/session/view_models/session_view_model.dart';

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

  /// Doluysa yazmalar sunucu onayını bekler.
  Completer<void>? ack;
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
        pending: ack != null,
      ),
    );
    _emit();
    if (ack case final ack?) {
      await ack.future;
      items = [
        for (final i in items)
          ListItem(
            id: i.id,
            list: i.list,
            text: i.text,
            createdBy: i.createdBy,
            createdAt: i.createdAt,
          ),
      ];
      _emit();
    }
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

class FakeChores implements ChoresRepository {
  final _choreStream = StreamController<List<Chore>>.broadcast();
  final _logStream = StreamController<List<ChoreLog>>.broadcast();
  List<Chore> chores = [];
  List<ChoreLog> log = [];

  void emit() {
    _choreStream.add(List.of(chores));
    _logStream.add(List.of(log));
  }

  @override
  Stream<List<Chore>> watchChores(String homeId) async* {
    yield List.of(chores);
    yield* _choreStream.stream;
  }

  @override
  Stream<List<ChoreLog>> watchLog(String homeId, DateTime since) async* {
    yield List.of(log);
    yield* _logStream.stream;
  }

  void _put(Chore old, String turn, String due, int round) {
    chores = [
      for (final c in chores)
        if (c.id == old.id)
          Chore(
            id: c.id,
            title: c.title,
            everyDays: c.everyDays,
            turn: turn,
            due: due,
            round: round,
          )
        else
          c,
    ];
  }

  @override
  Future<void> add(
    String homeId,
    String userId, {
    required String title,
    required int everyDays,
    required String turn,
    required String due,
  }) async {
    chores.add(
      Chore(
        id: 'c${chores.length}',
        title: title,
        everyDays: everyDays,
        turn: turn,
        due: due,
        round: 0,
      ),
    );
    emit();
  }

  @override
  Future<void> complete(
    String homeId,
    String userId,
    Chore chore, {
    required String nextTurn,
    required String nextDue,
  }) async {
    _put(chore, nextTurn, nextDue, chore.round + 1);
    log.insert(
      0,
      ChoreLog(
        id: '${chore.id}_${chore.round}',
        title: chore.title,
        doneBy: userId,
        doneAt: DateTime.now(),
      ),
    );
    emit();
  }

  @override
  Future<void> undoComplete(String homeId, Chore chore) async {
    _put(chore, chore.turn, chore.due, chore.round + 2);
    log.removeWhere((e) => e.id == '${chore.id}_${chore.round}');
    emit();
  }

  @override
  Future<void> delete(String homeId, Chore chore) async {
    chores.removeWhere((c) => c.id == chore.id);
    emit();
  }
}

class FakeExpenses implements ExpensesRepository {
  final _stream = StreamController<List<Expense>>.broadcast();
  List<Expense> all = [];

  @override
  Stream<List<Expense>> watchExpenses(String homeId) async* {
    yield List.of(all);
    yield* _stream.stream;
  }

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
  }) async {
    if (all.any((e) => e.id == id)) throw Exception('zaten var');
    all.insert(
      0,
      Expense(
        id: id ?? 'e${all.length}',
        kind: kind,
        title: title,
        amount: amount,
        paidBy: paidBy,
        shares: shares,
        createdBy: userId,
        createdAt: DateTime(2026),
      ),
    );
    _stream.add(List.of(all));
  }

  @override
  Future<void> delete(String homeId, Expense expense) async {
    all.removeWhere((e) => e.id == expense.id);
    _stream.add(List.of(all));
  }
}

class FakeConnectivity implements ConnectivityService {
  final _stream = StreamController<bool>.broadcast();

  void set(bool online) => _stream.add(online);

  @override
  Stream<bool> watchOnline() async* {
    yield true;
    yield* _stream.stream;
  }
}

/// Önbellekte ev olmayan, sunucuya da ulaşamayan durum.
class SilentHomes extends FakeHomes {
  @override
  Stream<Home?> watchHome(String userId) => StreamController<Home?>().stream;
}

class FakeNotifications implements NotificationService {
  final _taps = StreamController<AlertTab>.broadcast();
  final shown = <String>[];
  List<Reminder> reminders = [];
  int asked = 0;

  void tap(AlertTab tab) => _taps.add(tab);

  @override
  Stream<AlertTab> get taps => _taps.stream;

  @override
  AlertTab? takeLaunchTab() => null;

  @override
  Future<void> init() async {}

  @override
  Future<void> requestPermission() async => asked++;

  @override
  Future<void> show(AlertTab tab, String title, String body) async =>
      shown.add('$title / $body');

  @override
  Future<void> setReminders(List<Reminder> list) async => reminders = list;

  @override
  Future<void> cancelAll() async => reminders = [];
}

void main() {
  late FakeExpenses expenses;
  late FakeConnectivity network;
  late FakeNotifications notes;
  late FakeChores chores;
  late FakeAuth auth;
  late FakeItems items;
  late FakeHomes homes;

  Future<void> start(
    WidgetTester tester, {
    AppUser? user,
    FakeHomes? withHomes,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    auth = FakeAuth();
    homes = withHomes ?? FakeHomes();
    items = FakeItems();
    chores = FakeChores();
    notes = FakeNotifications();
    network = FakeConnectivity();
    expenses = FakeExpenses();
    await tester.pumpWidget(
      RoomiesApp(
        auth: auth,
        homes: homes,
        items: items,
        chores: chores,
        notifications: notes,
        connectivity: network,
        expenses: expenses,
      ),
    );
    auth.emit(user);
    if (withHomes != null) return tester.pump();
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

  testWidgets('ev işi: ekle, tamamla, geri al, sil', (tester) async {
    await start(tester, user: me);
    await homes.joinHome(me, FakeHomes.code);
    await tester.pumpAndSettle();
    await tapText(tester, 'Ev işleri');
    expect(find.textContaining('İlk işi ekle'), findsOneWidget);

    await tapText(tester, 'Ev işi ekle');
    await tapText(tester, 'Ekle');
    expect(find.text('İşin adını yaz.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, ' Çöp ');
    await tapText(tester, '3 günde bir');
    await tapText(tester, 'Ekle');
    expect(find.text('Sıra sende · bugün'), findsOneWidget);
    expect(find.text('1'), findsOneWidget); // sekmedeki uyarı

    await tester.tap(find.byTooltip('Çöp: yapıldı'));
    await tester.pumpAndSettle();
    expect(find.text('Sıra: Ece · 3 gün sonra'), findsOneWidget);
    expect(find.text('Sen: 1 iş'), findsOneWidget);
    expect(find.text('Sen · Çöp · bugün'), findsOneWidget);

    await tester.tap(find.text('Geri al'));
    await tester.pumpAndSettle();
    expect(find.text('Sıra sende · bugün'), findsOneWidget);
    expect(find.text('Sen: 1 iş'), findsNothing);

    // Geciken ve sırası evden ayrılmış kişide kalan iş ilk üyeye geçer.
    chores.chores.add(
      Chore(
        id: 'c9',
        title: 'Banyo',
        everyDays: 7,
        turn: 'giden',
        due: Day.add(Day.of(DateTime.now()), -2),
        round: 4,
      ),
    );
    chores.emit();
    await tester.pumpAndSettle();
    expect(find.text('Sıra: Ece · 2 gün gecikti'), findsOneWidget);

    await tester.tap(find.byTooltip('Banyo: sil'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Sil');
    expect(find.text('Banyo'), findsNothing);
  });

  testWidgets('çevrimdışı ekleme ve eşitlenme', (tester) async {
    await start(tester, user: me);
    await homes.joinHome(me, FakeHomes.code);
    await tester.pumpAndSettle();
    expect(find.textContaining('Çevrimdışı'), findsNothing);

    network.set(false);
    await tester.pumpAndSettle();
    expect(find.textContaining('bağlanınca gönderilir'), findsOneWidget);

    items.ack = Completer();
    for (final text in ['Süt', 'Ekmek']) {
      await tester.enterText(find.byType(TextField).first, text);
      await tester.tap(find.byTooltip('Alışverişe ekle'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Çevrimdışısın · 2 değişiklik bekliyor'), findsOneWidget);
    expect(find.text('Sen ekledin · gönderilecek'), findsNWidgets(2));

    network.set(true);
    await tester.pumpAndSettle();
    expect(find.text('2 değişiklik gönderiliyor'), findsOneWidget);

    items.ack!.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Hepsi gönderildi'), findsOneWidget);
    expect(find.text('Sen ekledin'), findsNWidgets(2));
    await tester.pump(SyncViewModel.syncedFor);
    await tester.pumpAndSettle();
    expect(find.text('Hepsi gönderildi'), findsNothing);

    // Çevrimiçi yazmada şerit çıkmaz.
    items.ack = Completer();
    await tester.enterText(find.byType(TextField).first, 'Su');
    await tester.tap(find.byTooltip('Alışverişe ekle'));
    await tester.pumpAndSettle();
    expect(find.textContaining('gönder'), findsNothing);
    items.ack!.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('eve ulaşılamazsa sonsuza dek beklenmez', (tester) async {
    await start(tester, user: me, withHomes: SilentHomes());
    await tester.pump(SessionViewModel.loadTimeout);
    await tester.pumpAndSettle();
    expect(find.text('Tekrar dene'), findsOneWidget);
    auth.emit(null);
    await tester.pumpAndSettle();
  });

  testWidgets('masraf: ekle, paylaş, öde, sil', (tester) async {
    await start(tester, user: me);
    await homes.joinHome(me, FakeHomes.code);
    await tester.pumpAndSettle();

    // Başka sekmedeyken gelen masraf bildirilir, ilgisizi bildirilmez.
    await expenses.add(
      'h1',
      'u2',
      kind: ExpenseKind.expense,
      title: 'Elektrik',
      amount: 30001,
      paidBy: 'u2',
      shares: ['u2', 'u1'],
    );
    await tester.pumpAndSettle();
    expect(notes.shown, [
      'Ece masraf ekledi: Elektrik / Toplam 300,01 ₺, payın 150,00 ₺',
    ]);

    await tapText(tester, 'Masraflar');
    expect(find.text('Borcun var'), findsOneWidget);
    expect(find.text('Sen → Ece'), findsOneWidget);
    expect(find.text('Ece ödedi · payın 150,00 ₺'), findsOneWidget);
    expect(find.byTooltip('Elektrik: sil'), findsNothing);

    await tapText(tester, 'Masraf ekle');
    await tapText(tester, 'Ekle');
    expect(find.text('Ne için olduğunu yaz.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Pizza');
    await tester.enterText(find.byType(TextField).last, 'abc');
    await tapText(tester, 'Ekle');
    expect(find.textContaining('Tutarı'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, '1.000,00');
    await tester.pumpAndSettle();
    expect(find.text('Kişi başı 500,00 ₺'), findsOneWidget);
    await tapText(tester, 'Ekle');
    expect(find.text('Alacağın var'), findsOneWidget);
    expect(find.text('Ece → Sen'), findsOneWidget);
    expect(find.text('350,00 ₺'), findsNWidgets(2));

    await tapText(tester, 'Ödendi');
    await tapText(tester, 'Kaydet');
    expect(find.text('Hesabın kapalı'), findsOneWidget);
    expect(find.text('Kimsenin kimseye borcu yok.'), findsOneWidget);
    expect(expenses.all.first.id, 'pay_u2_u1_0');

    await tester.ensureVisible(find.byTooltip('Ödeme: sil'));
    await tester.tap(find.byTooltip('Ödeme: sil'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Sil');
    expect(find.text('Alacağın var'), findsOneWidget);

    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, 900));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Menü'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Evden ayrıl');
    expect(find.textContaining('hesabın kapanmadı'), findsOneWidget);
  });

  testWidgets('erişilebilirlik: dokunma alanı ve etiketler', (tester) async {
    final handle = tester.ensureSemantics();
    await start(tester, user: me);
    Future<void> check() async {
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    }

    await check();
    await homes.joinHome(me, FakeHomes.code);
    await items.add('h1', 'u2', ListKind.shopping, 'Süt');
    await tester.pumpAndSettle();
    await check();
    await tapText(tester, 'Ev işleri');
    await chores.add(
      'h1',
      'u1',
      title: 'Çöp',
      everyDays: 7,
      turn: 'u1',
      due: '2026-01-01',
    );
    await tester.pumpAndSettle();
    await check();
    await expenses.add(
      'h1',
      'u1',
      kind: ExpenseKind.expense,
      title: 'Pizza',
      amount: 5000,
      paidBy: 'u1',
      shares: ['u1', 'u2'],
    );
    await tapText(tester, 'Masraflar');
    await check();
    handle.dispose();
  });

  test('renk kontrastı', () {
    double ratio(Color a, Color b) {
      final x = a.computeLuminance() + 0.05;
      final y = b.computeLuminance() + 0.05;
      return x > y ? x / y : y / x;
    }

    for (final p in [DoorPalette.light, DoorPalette.dark]) {
      for (final (name, a, b) in [
        ('mürekkep', p.ink, p.paper),
        ('soluk mürekkep', p.inkSoft, p.paper),
        ('hata', p.error, p.paper),
        ('kapı yazısı', p.onDoor, p.door),
        ('kapı gölge yazısı', p.onDoor, p.doorShade),
        for (final (i, m) in p.magnets.indexed) ...[
          ('mıknatıs $i kağıtta', m, p.paper),
          ('mıknatıs $i üstünde beyaz', Colors.white, m),
        ],
      ]) {
        expect(ratio(a, b), greaterThanOrEqualTo(4.5), reason: name);
      }
    }
  });

  test('para yazımı', () {
    expect(Money.format(125050), '1.250,50 ₺');
    expect(Money.format(5), '0,05 ₺');
    expect(Money.format(100000000), '1.000.000,00 ₺');
    for (final (text, value) in [
      ('1.250,50', 125050),
      ('1250.5', 125050),
      ('1.250', 125000),
      ('12,5 ₺', 1250),
      ('1000000', 100000000),
    ]) {
      expect(Money.parse(text), value, reason: text);
    }
    for (final text in ['', '0', '-5', 'abc', '1,234', '1.2.3', '1000000,01']) {
      expect(Money.parse(text), isNull, reason: text);
    }
  });

  test('borç hesabı', () {
    Expense e(int amount, String by, List<String> shares) => Expense(
      id: '',
      kind: ExpenseKind.expense,
      title: '',
      amount: amount,
      paidBy: by,
      shares: shares,
      createdBy: by,
      createdAt: DateTime(2026),
    );
    final list = [
      e(10000, 'a', ['a', 'b', 'c']),
      e(101, 'b', ['a', 'c']),
      e(7, 'c', ['b']),
    ];
    final net = Ledger.balances(list);
    expect(net.values.fold(0, (a, b) => a + b), 0);
    expect(net['a'], 10000 - 3334 - 51);
    final debts = Ledger.simplify(net);
    expect(debts.length, lessThanOrEqualTo(2));
    // Borçlar ödenince herkes sıfırlanır.
    expect(
      Ledger.balances([
        ...list,
        for (final d in debts) e(d.amount, d.from, [d.to]),
      ]),
      isEmpty,
    );
    expect(Ledger.simplify({}), isEmpty);
  });

  testWidgets('bildirimler', (tester) async {
    await start(tester, user: me);
    await homes.createHome(me, 'Ev');
    await tester.pumpAndSettle();
    expect(notes.asked, 0);
    await homes.leaveHome(me, homes.current!);
    await homes.joinHome(me, FakeHomes.code);
    await tester.pumpAndSettle();
    expect(notes.asked, 1);

    // Listeye bakarken bildirim yok; diğer sekmedeyken var.
    await items.add('h1', 'u2', ListKind.shopping, 'Ekmek');
    await tester.pumpAndSettle();
    expect(notes.shown, isEmpty);
    await tapText(tester, 'Ev işleri');
    await items.add('h1', 'u1', ListKind.shopping, 'Benim');
    await items.add('h1', 'u2', ListKind.shopping, 'Süt');
    await tester.pumpAndSettle();
    expect(notes.shown, ['Ece alışverişe ekledi / Süt']);
    notes.shown.clear();

    // Dokununca ilgili sekme açılır.
    notes.tap(AlertTab.lists);
    await tester.pumpAndSettle();
    expect(find.text('Alışveriş'), findsOneWidget);

    // Sıra Ece'de, sonra Ece yapınca bana geçer.
    final today = Day.of(DateTime.now());
    final later = Day.add(today, 3);
    final chore = Chore(
      id: 'c1',
      title: 'Çöp',
      everyDays: 3,
      turn: 'u2',
      due: today,
      round: 0,
      createdBy: 'u2',
    );
    chores.chores = [chore];
    chores.emit();
    await tester.pumpAndSettle();
    expect(notes.shown, isEmpty);
    expect(notes.reminders, isEmpty);
    await chores.complete('h1', 'u2', chore, nextTurn: 'u1', nextDue: later);
    await tester.pumpAndSettle();
    expect(notes.shown, ['Sıra sende: Çöp / 3 gün sonra yapılacak']);
    expect(Day.of(notes.reminders.single.at), later);
    expect(notes.reminders.single.at.hour, HomeAlerts.hour);

    // Yapıp geri alınca kendime bildirim gelmez.
    notes.shown.clear();
    await tapText(tester, 'Ev işleri');
    await tester.tap(find.byTooltip('Çöp: yapıldı'));
    await tester.pumpAndSettle();
    expect(notes.reminders, isEmpty);
    await tapText(tester, 'Listeler');
    await tester.tap(find.text('Geri al'));
    await tester.pumpAndSettle();
    expect(notes.shown, isEmpty);
    expect(notes.reminders, hasLength(1));

    auth.emit(null);
    await tester.pumpAndSettle();
    expect(notes.reminders, isEmpty);
  });

  test('hatırlatma zamanı', () {
    final morning = DateTime(2026, 12, 31, 8);
    final noon = DateTime(2026, 12, 31, 12);
    DateTime at(String due, DateTime now) => HomeAlerts.reminderTime(due, now);
    expect(at('2027-01-03', noon), DateTime(2027, 1, 3, 10));
    expect(at('2026-12-31', morning), DateTime(2026, 12, 31, 10));
    expect(at('2026-12-31', noon), DateTime(2027, 1, 1, 10));
    expect(at('2026-12-20', morning), DateTime(2026, 12, 31, 10));
  });

  test('gün hesabı', () {
    expect(Day.add('2026-12-30', 3), '2027-01-02');
    expect(Day.add('2028-02-28', 1), '2028-02-29');
    expect(Day.between('2026-12-30', '2027-01-02'), 3);
    expect(Day.between('2026-03-30', '2026-03-28'), -2);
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
    await chores.add(
      'h1',
      'u1',
      title: 'y' * 60,
      everyDays: 14,
      turn: 'u1',
      due: '2020-01-01',
    );
    await tapText(tester, 'Ev işleri');
    expect(tester.takeException(), isNull);
    await tapText(tester, 'Ev işi ekle');
    expect(tester.takeException(), isNull);
    Navigator.of(tester.element(find.text('Hangi iş?'))).pop();
    await tester.pumpAndSettle();
    await expenses.add(
      'h1',
      'u1',
      kind: ExpenseKind.expense,
      title: 'z' * 60,
      amount: Money.max,
      paidBy: 'u1',
      shares: ['giden'],
    );
    await tapText(tester, 'Masraflar');
    expect(tester.takeException(), isNull);
    await tapText(tester, 'Masraf ekle');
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
