// Dosya biçimi ekranı: telefon genişliğinde taşmadan açılır, yapılan ayar saklanır.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/data/repositories/ledger.dart';
import 'package:mizan/data/services/sqlite_store.dart';
import 'package:mizan/domain/export.dart';
import 'package:mizan/domain/posting.dart';
import 'package:mizan/ui/core/themes/app_theme.dart';
import 'package:mizan/ui/features/advisor/views/export_layout_screen.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  testWidgets('dar ekranda taşmaz; ayraç ve hesap eşlemesi kaydedilir', (t) async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    t.view.physicalSize = const Size(360 * 3, 780 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);

    late Ledger ledger;
    await t.runAsync(() async {
      ledger = Ledger(await SqliteStore.open(path: inMemoryDatabasePath), null);
      await ledger.startDemo(Role.advisor);
    });
    final company = ledger.companies.firstWhere((c) => ledger.docsOf(c.id!).any((d) => d.status.booked && d.lines.isNotEmpty));
    final id = company.id!;
    final code = suggestEntries(ledger.docsOf(id).firstWhere((d) => d.status.booked && d.lines.isNotEmpty), company).first.account;
    await t.pumpWidget(
      ChangeNotifierProvider<Ledger>.value(
        value: ledger,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (c) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => Navigator.push(c, MaterialPageRoute<void>(builder: (_) => ExportLayoutScreen(companyId: id))),
                  child: const Text('aç'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('aç'));
    await t.pumpAndSettle();
    expect(find.text('Dosya biçimi'), findsOneWidget);

    final list = find.descendant(of: find.byType(ExportLayoutScreen), matching: find.byType(Scrollable)).first;
    await t.scrollUntilVisible(find.text('Sekme'), 300, scrollable: list);
    await t.tap(find.text(','));
    await t.pump();
    final mapField = find.byKey(ValueKey('hesap-$code'));
    await t.scrollUntilVisible(mapField, 300, scrollable: list);
    await t.enterText(mapField, '$code.08');
    await t.runAsync(() async {
      await t.tap(find.text('Kaydet'));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await t.pumpAndSettle();

    expect(ledger.exportLayout.separator, ',');
    expect(ledger.exportLayout.accountMap[code], '$code.08');
    expect(ledger.exportLayout.columns.map((c) => c.field), ExportLayout.fisAktarim.columns.map((c) => c.field));
  });
}
