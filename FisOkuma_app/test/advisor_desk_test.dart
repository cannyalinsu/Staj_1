// Web müşavir masası: geniş ekranda iki bölme, dar ekranda telefon düzeni.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/data/repositories/ledger.dart';
import 'package:mizan/data/services/auth_service.dart';
import 'package:mizan/data/services/sqlite_store.dart';
import 'package:mizan/ui/app.dart';
import 'package:mizan/ui/features/advisor/views/advisor_desk.dart';
import 'package:mizan/ui/features/advisor/views/advisor_home_screen.dart';
import 'package:mizan/ui/features/advisor/views/queue_screen.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<Ledger> pumpApp(WidgetTester t, Size size) async {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  late Ledger ledger;
  await t.runAsync(() async {
    ledger = Ledger(await SqliteStore.open(path: inMemoryDatabasePath), null);
    await ledger.startDemo(Role.advisor);
  });
  await t.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<Ledger>.value(value: ledger),
        Provider<AuthService?>.value(value: null),
      ],
      child: const MizanApp(),
    ),
  );
  await t.pumpAndSettle();
  return ledger;
}

void main() {
  testWidgets('geniş ekranda liste solda kalır, kuyruk sağda açılır; geri ok boş masaya döner', (t) async {
    final ledger = await pumpApp(t, const Size(1440, 900));
    expect(find.byType(AdvisorDesk), findsOneWidget);
    expect(find.text('Mükellef seç'), findsOneWidget);

    final name = ledger.companies.first.name;
    await t.tap(find.text(name));
    await t.pumpAndSettle();
    expect(find.byType(QueueScreen), findsOneWidget);
    expect(find.byType(AdvisorHomeScreen), findsOneWidget, reason: 'sol liste yerinde kalmalı');
    expect(t.getTopLeft(find.byType(QueueScreen)).dx, greaterThan(400));

    // Başka firmaya geçince sağ bölme yenilenir, tek kuyruk açık kalır.
    await t.tap(find.text(ledger.companies.last.name));
    await t.pumpAndSettle();
    expect(find.byType(QueueScreen), findsOneWidget);

    await t.tap(find.byTooltip('Geri'));
    await t.pumpAndSettle();
    expect(find.byType(QueueScreen), findsNothing);
    expect(find.text('Mükellef seç'), findsOneWidget);
    expect(find.byTooltip('Geri'), findsNothing, reason: 'boş masada geri ok olmamalı');
  });

  testWidgets('telefon genişliğinde eski düzen: firma ayrı sayfada açılır', (t) async {
    final ledger = await pumpApp(t, const Size(400, 860));
    expect(find.byType(AdvisorDesk), findsNothing);
    await t.tap(find.text(ledger.companies.first.name));
    await t.pumpAndSettle();
    expect(find.byType(QueueScreen), findsOneWidget);
    expect(find.byType(AdvisorHomeScreen), findsNothing);
  });
}
