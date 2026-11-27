import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:staj1_app/app.dart';
import 'package:staj1_app/data/repositories/folder_repository.dart';
import 'package:staj1_app/data/repositories/note_repository.dart';
import 'package:staj1_app/data/services/image_picker_service.dart';
import 'package:staj1_app/data/services/image_storage_service.dart';
import 'package:staj1_app/data/services/pdf_picker_service.dart';
import 'package:staj1_app/data/services/pdf_renderer_service.dart';
import 'package:staj1_app/data/services/settings_service.dart';
import 'package:staj1_app/domain/models/drawing.dart';
import 'package:staj1_app/ui/core/view_models/paper_preference.dart';
import 'package:staj1_app/ui/core/view_models/theme_view_model.dart';
import 'package:staj1_app/ui/core/widgets/drawing_preview.dart';

import 'testing/fakes.dart';

class FakeSettingsService implements SettingsService {
  String? themeMode;

  @override
  Future<String?> getThemeMode() async => themeMode;

  @override
  Future<void> setThemeMode(String value) async => themeMode = value;

  String? paperStyle;

  @override
  Future<String?> getPaperStyle() async => paperStyle;

  @override
  Future<void> setPaperStyle(String value) async => paperStyle = value;
}

void main() {
  late FakeNoteRepository notes;
  late FakeFolderRepository folders;
  late FakeSettingsService settings;
  late FakePdfPicker pdfPicker;

  setUp(() {
    notes = FakeNoteRepository();
    folders = FakeFolderRepository(notes: notes);
    settings = FakeSettingsService();
    pdfPicker = FakePdfPicker();
  });

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<NoteRepository>.value(value: notes),
          ChangeNotifierProvider<FolderRepository>.value(value: folders),
          ChangeNotifierProvider(
            create: (_) => ThemeViewModel(settings: settings),
          ),
          Provider(create: (_) => PaperPreference(settings: settings)),
          Provider<ImageStorageService>.value(value: FakeImageStorage()),
          Provider<ImagePickerService>.value(value: FakeImagePicker()),
          Provider<PdfStorageService>.value(value: FakePdfStorage()),
          Provider<PdfPickerService>.value(value: pdfPicker),
          Provider<PdfRendererService>.value(value: FakePdfRenderer()),
        ],
        child: const NotesApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('boş listede yönlendirme mesajı görünür', (tester) async {
    await pumpApp(tester);

    expect(find.text('Notlarım'), findsOneWidget);
    expect(find.textContaining('Boş bir sayfa'), findsOneWidget);
  });

  testWidgets('yeni not yazılıp geri dönülünce listede görünür', (
    tester,
  ) async {
    await pumpApp(tester);

    await tester.tap(find.text('Yeni not'));
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextField, 'Başlık'), 'Market');
    await tester.enterText(
      find.widgetWithText(TextField, 'Notunu yaz...'),
      'Süt, ekmek',
    );
    await tester.tap(find.byTooltip('Geri').last);
    await tester.pumpAndSettle();

    expect(find.text('Market'), findsOneWidget);
    expect(find.text('Süt, ekmek'), findsOneWidget);
    expect(notes.notes, hasLength(1));
  });

  testWidgets('arama notları filtreler', (tester) async {
    await notes.saveNote(testNote(title: 'Fizik ödevi', content: ''));
    await notes.saveNote(testNote(title: 'Market', content: ''));
    await pumpApp(tester);

    await tester.tap(find.byTooltip('Ara'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'fizik');
    await tester.pumpAndSettle();

    expect(find.text('Fizik ödevi'), findsOneWidget);
    expect(find.text('Market'), findsNothing);
  });

  testWidgets('kaydırarak silinen not geri alınabilir', (tester) async {
    await notes.saveNote(testNote(title: 'Silinecek'));
    await pumpApp(tester);

    await tester.drag(find.text('Silinecek'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(find.text('Silinecek'), findsNothing);
    expect(notes.notes, isEmpty);

    await tester.tap(find.text('Geri al'));
    await tester.pumpAndSettle();
    expect(find.text('Silinecek'), findsOneWidget);
  });

  testWidgets('menüden klasör oluşturulur ve seçilir', (tester) async {
    await pumpApp(tester);

    await tester.tap(find.byTooltip('Gezinme menüsünü aç'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yeni klasör'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Okul');
    await tester.pump(); // buton etkinleşsin
    await tester.tap(find.text('Oluştur'));
    await tester.pumpAndSettle();

    // Yeni klasör seçili olur ve başlıkta görünür.
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Okul'))
          .selected,
      isTrue,
    );
    expect(folders.folders.values.single.name, 'Okul');
  });

  testWidgets('nota el yazısı eklenir ve listede önizlemesi görünür', (
    tester,
  ) async {
    await pumpApp(tester);

    await tester.tap(find.text('Yeni not'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('El yazısı ekle'));
    await tester.pumpAndSettle();
    expect(find.text('El yazısı'), findsOneWidget);

    // Sayfaya parmakla bir çizgi çiz.
    final canvas = find.byKey(const Key('drawing-canvas'));
    final gesture = await tester.startGesture(tester.getCenter(canvas));
    for (var i = 1; i <= 10; i++) {
      await gesture.moveBy(const Offset(10, 6));
    }
    await gesture.up();
    await tester.pump();
    expect(find.byTooltip('Geri al'), findsOneWidget);

    await tester.tap(find.byTooltip('Bitti'));
    await tester.pumpAndSettle();

    // Not ekranında önizleme ve kaldırma butonu var.
    expect(find.byType(DrawingPreview), findsOneWidget);
    expect(find.byTooltip('El yazısını kaldır'), findsOneWidget);

    await tester.tap(find.byTooltip('Geri').last);
    await tester.pumpAndSettle();

    final saved = notes.notes.values.single;
    expect(saved.drawing!.strokes.single.points.length, greaterThan(5));
    // Listedeki kartta da önizleme görünür.
    expect(find.byType(DrawingPreview), findsOneWidget);
  });

  testWidgets('el yazısı ekranında geri tuşu da çizimi kaydeder', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.text('Yeni not'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('El yazısı ekle'));
    await tester.pumpAndSettle();

    await tester.tapAt(
      tester.getCenter(find.byKey(const Key('drawing-canvas'))),
    );
    await tester.pump();

    // Android geri tuşu.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.byType(DrawingPreview), findsOneWidget);
  });

  testWidgets(
    'kareli kağıt seçilir, notta saklanır ve sonraki çizimde hatırlanır',
    (tester) async {
      await pumpApp(tester);
      await tester.tap(find.text('Yeni not'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('El yazısı ekle'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Kağıt türü'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(CheckedPopupMenuItem<PaperStyle>, 'Kareli'),
      );
      await tester.pumpAndSettle();

      await tester.tapAt(
        tester.getCenter(find.byKey(const Key('drawing-canvas'))),
      );
      await tester.pump();
      await tester.tap(find.byTooltip('Bitti'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Geri').last);
      await tester.pumpAndSettle();

      expect(notes.notes.values.single.drawing!.paper, PaperStyle.grid);
      expect(settings.paperStyle, 'grid', reason: 'son seçim ayarlara yazılır');
    },
  );

  testWidgets(
    'uzun basıp sabitlenen not "Sabitlenmiş" başlığı altında en üste çıkar',
    (tester) async {
      await notes.saveNote(
        testNote(title: 'Önemli', updatedAt: DateTime(2026, 1, 1)),
      );
      await notes.saveNote(
        testNote(title: 'Yeni', updatedAt: DateTime(2026, 6, 1)),
      );
      await pumpApp(tester);
      expect(find.text('Sabitlenmiş'), findsNothing);

      await tester.longPress(find.text('Önemli'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sabitle'));
      await tester.pumpAndSettle();

      expect(find.text('Sabitlenmiş'), findsOneWidget);
      expect(find.text('Diğer notlar'), findsOneWidget);
      final pinnedY = tester.getTopLeft(find.text('Önemli')).dy;
      final otherY = tester.getTopLeft(find.text('Yeni')).dy;
      expect(pinnedY, lessThan(otherY));
    },
  );

  testWidgets(
    'yapılacaklar listesi eklenir, madde işaretlenir ve kartta ilerleme görünür',
    (tester) async {
      await pumpApp(tester);
      await tester.tap(find.text('Yeni not'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Yapılacak ekle'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Madde'), 'Süt al');
      await tester.testTextInput.receiveAction(
        TextInputAction.next,
      ); // Enter: yeni madde
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Madde').last,
        'Ekmek al',
      );
      await tester.pump();

      await tester.tap(find.byType(Checkbox).first);
      await tester.pumpAndSettle();
      expect(find.text('Yapılacaklar  1/2'), findsOneWidget);

      await tester.tap(find.byTooltip('Geri').last);
      await tester.pumpAndSettle();

      final saved = notes.notes.values.single;
      expect(saved.checklist.map((i) => (i.text, i.done)), [
        ('Ekmek al', false),
        ('Süt al', true),
      ]);
      expect(find.text('1/2'), findsOneWidget);
    },
  );

  testWidgets('etiket eklenir; yan menüden etikete göre filtrelenir', (
    tester,
  ) async {
    await notes.saveNote(testNote(title: 'Market'));
    await pumpApp(tester);

    await tester.tap(find.text('Yeni not'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Başlık'),
      'Fizik ödevi',
    );
    await tester.tap(find.byTooltip('Etiket ekle'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'ör. ödev'), 'ödev');
    await tester.pump();
    await tester.tap(find.text('Ekle'));
    await tester.pumpAndSettle();
    expect(find.text('#ödev'), findsOneWidget);

    await tester.tap(find.byTooltip('Geri').last);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Gezinme menüsünü aç'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('#ödev').last);
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '#ödev'))
          .selected,
      isTrue,
    );
    expect(find.text('Fizik ödevi'), findsOneWidget);
    expect(find.text('Market'), findsNothing);
  });

  testWidgets('PDF eklenir, açılır, sayfaya not alınır ve notta saklanır', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.text('Yeni not'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('PDF ekle'));
    await tester.pumpAndSettle();
    expect(find.text('Ders notları.pdf'), findsOneWidget);

    // PDF'i aç: sayfalar görünür.
    await tester.tap(find.text('Ders notları.pdf'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pdf-page-1')), findsOneWidget);

    // Not alma modunu aç ve ilk sayfaya çiz.
    await tester.tap(find.byTooltip('Sayfaya not al'));
    await tester.pumpAndSettle();
    final page = find.byKey(const ValueKey('pdf-page-1'));
    // Sayfa test ekranından uzun; ortası ekran dışında kalır, üst kısmından çiz.
    final start = tester.getTopLeft(page) + const Offset(100, 100);
    final gesture = await tester.startGesture(start);
    for (var i = 0; i < 8; i++) {
      await gesture.moveBy(const Offset(12, 4));
    }
    await gesture.up();
    await tester.pump();

    // Geri dön: not ekranı "1 sayfada notun var" göstermeli.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('1 sayfada notun var'), findsOneWidget);

    await tester.tap(find.byTooltip('Geri').last);
    await tester.pumpAndSettle();
    final saved = notes.notes.values.single.pdf!;
    expect(saved.annotations.keys, [1]);
    expect(
      find.text('Ders notları.pdf'),
      findsWidgets,
      reason: 'kartta PDF adı',
    );
  });
}
