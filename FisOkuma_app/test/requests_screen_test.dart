// İstenen belgeler ekranı: dar telefonda taşmadan açılır, açık istek notla yanıtlanır, yanıtlanan altta kalır.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/data/repositories/ledger.dart';
import 'package:mizan/data/services/api_auth.dart';
import 'package:mizan/data/services/api_client.dart';
import 'package:mizan/data/services/api_store.dart';
import 'package:mizan/data/services/sqlite_store.dart';
import 'package:mizan/ui/core/themes/app_theme.dart';
import 'package:mizan/ui/features/client/views/requests_screen.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/fake_mizan_api.dart';

void main() {
  testWidgets('açık istek notla yanıtlanır; boş yanıt ekranda reddedilir', (t) async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    t.view.physicalSize = const Size(360 * 3, 780 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);

    final server = FakeMizanApi()..addUser('mehmet@ornek.com', 'uzun-bir-sifre');
    final companyId = server.addCompany('Deniz Gıda');
    server.members[companyId]!.add('u1');
    final open = server.addRequest(companyId, 'Kasım kira faturası', note: 'Kasım ayının kira faturası eksik.', due: '2026-12-20');
    final done = server.addRequest(companyId, 'Banka ekstresi');
    server.docRequests[done]!
      ..['status'] = 'closed'
      ..['reply'] = 'Yükledim';

    late Ledger ledger;
    await t.runAsync(() async {
      final local = await SqliteStore.open(path: inMemoryDatabasePath);
      await local.clear();
      final api = ApiClient('https://api.test', MemorySessionVault(), client: server.client);
      final auth = ApiAuth(api);
      expect(await auth.signIn('mehmet@ornek.com', 'uzun-bir-sifre'), isNull);
      ledger = Ledger(local, auth, cloudStore: (u) => ApiStore(api, local, u.uid, poll: const Duration(hours: 1)));
      await ledger.useCloud();
    });

    await t.pumpWidget(
      ChangeNotifierProvider<Ledger>.value(
        value: ledger,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: RequestsScreen(companyId: companyId),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('BEKLEYEN (1)'), findsOneWidget);
    expect(find.text('Son gün 20.12.2026'), findsOneWidget);
    expect(find.text('Tamamlandı'), findsOneWidget);
    expect(find.text('Notun: Yükledim'), findsOneWidget);

    await t.tap(find.text('Yanıtla'));
    await t.pumpAndSettle();
    expect(find.text('Bu firmada gönderilmiş belge yok. Önce belgeyi ekle.'), findsOneWidget);
    await t.tap(find.text('Yanıtı gönder'));
    await t.pump();
    expect(find.text('Bir belge seç ya da not yaz.'), findsOneWidget);
    expect(server.docRequests[open]!['status'], 'open');

    await t.enterText(find.byType(TextField), 'Bu ay kira ödenmedi, fatura kesilmedi.');
    await t.tap(find.text('Yanıtı gönder'));
    await t.pumpAndSettle();
    expect(server.docRequests[open]!['reply'], 'Bu ay kira ödenmedi, fatura kesilmedi.');
    expect(find.text('Yanıtın müşavire gitti.'), findsOneWidget);
    expect(find.text('Yanıtın müşavirde'), findsOneWidget);
    expect(find.text('Yanıtla'), findsNothing);
    expect(t.takeException(), isNull);
  });
}
