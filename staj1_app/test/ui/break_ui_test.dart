// break-ui: ana ekranı gerçekçi en kötü verilerle zorlar.
//
// Demo verisi ("Market", tek satır) ekranı iyi gösterir; gerçek kullanıcı ise
// uzun ders adları, emoji, boş başlık, onlarca etiket ve büyük yazı boyutu
// kullanır. Bu test o veriyi 320dp genişlikte ve %200 yazı boyutunda verir,
// Flutter'ın taşma (overflow) hatalarını toplar.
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
import 'package:staj1_app/domain/models/checklist_item.dart';
import 'package:staj1_app/domain/models/drawing.dart';
import 'package:staj1_app/domain/models/note_pdf.dart';
import 'package:staj1_app/ui/core/view_models/paper_preference.dart';
import 'package:staj1_app/ui/core/view_models/theme_view_model.dart';

import '../testing/fakes.dart';
import '../widget_test.dart' show FakeSettingsService;

/// Gerçekçi en kötü veri. Her satır farklı bir sınırı zorlar.
Future<void> seedWorstCase(
  FakeNoteRepository notes,
  FakeFolderRepository folders,
) async {
  final longFolder = await folders.createFolder(
    'Mühendislik Termodinamiği II — Bahar',
  );
  await folders.createFolder('Ö');
  final date = DateTime(2026, 11, 20, 9);
  final checklist = [
    for (var i = 0; i < 37; i++)
      ChecklistItem(
        id: 'c$i',
        text: 'Soru ${i + 1}: Carnot çevrimi verimini hesapla',
        done: i < 12,
      ),
  ];
  const ink = Drawing(
    strokes: [
      Stroke(
        tool: StrokeTool.pen,
        color: 0xFF000000,
        width: 0.01,
        points: [Offset(0.1, 0.1), Offset(0.9, 0.2)],
      ),
    ],
    aspectRatio: 1.4,
  );

  // 1) Her şeyi olan uzun not.
  await notes.saveNote(
    testNote(
      title: 'Termodinamiğin İkinci Yasası ve Entropi: Carnot Çevrimi Üzerine Ayrıntılı Çalışma Notları',
      content: 'Entropi her zaman artar.\nİzole sistemlerde ΔS ≥ 0.\n' * 6,
      folderId: longFolder.id,
      updatedAt: date,
    ).copyWith(
      checklist: checklist,
      images: ['1.jpg', '2.jpg', '3.jpg', '4.jpg', '5.jpg'],
      tags: [
        'BilgisayarMühendisliğiFinali',
        'sınav-haftası-hazırlık',
        'önemli',
        'tekrar',
        'vize',
      ],
      pdf: () => const NotePdf(
        file: 'f.pdf',
        title: 'Fizik_102_Hafta_07_Elektromanyetik_Dalgalar_Ders_Notu_v3_final.pdf',
      ),
    ),
  );
  // 2) Tek harf.
  await notes.saveNote(testNote(title: '', content: 'a', updatedAt: date));
  // 3) Emoji ile başlayan, boşluksuz uzun kelime.
  await notes.saveNote(
    testNote(
      title: '🧪📚 Kimya',
      content: 'https://ders.ornek-universite.edu.tr/kimya/organik/hafta-12/sunum.pdf',
      updatedAt: date,
    ),
  );
  // 4) Sadece çizim (başlık ve metin yok).
  await notes.saveNote(
    testNote(
      title: '',
      content: '',
      updatedAt: date,
    ).copyWith(drawing: () => ink),
  );
  // 5-6) Sabitlenmiş: uzun başlıklı ve tamamen boş metinli.
  await notes.saveNote(
    testNote(
      title:
          'Final haftası çalışma programı — tüm dersler ve kaynaklar listesi',
      content: 'Pazartesi: Fizik\nSalı: Kimya\nÇarşamba: Matematik\n' * 4,
      updatedAt: date,
    ).copyWith(isPinned: true, tags: ['plan']),
  );
  await notes.saveNote(
    testNote(
      title: '',
      content: '',
      updatedAt: date,
    ).copyWith(isPinned: true, drawing: () => ink),
  );
}

void main() {
  late FakeNoteRepository notes;
  late FakeFolderRepository folders;

  setUp(() {
    notes = FakeNoteRepository();
    folders = FakeFolderRepository(notes: notes);
  });

  Future<List<String>> pumpAndCollect(
    WidgetTester tester, {
    required double width,
    required double textScale,
  }) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = Size(width * 3, 700 * 3);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final errors = <String>[];
    final original = FlutterError.onError;
    FlutterError.onError = (details) {
      final text = details.exceptionAsString();
      if (text.contains('overflowed') || text.contains('RenderFlex')) {
        errors.add(text.split('\n').first);
      } else {
        original?.call(details);
      }
    };
    addTearDown(() => FlutterError.onError = original);

    final settings = FakeSettingsService();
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
          Provider<PdfPickerService>.value(value: FakePdfPicker()),
          Provider<PdfRendererService>.value(value: FakePdfRenderer()),
        ],
        child: const NotesApp(),
      ),
    );
    await tester.pumpAndSettle();
    // Listenin sonuna kadar kaydır ki her satır çizilsin.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -3000));
    await tester.pumpAndSettle();
    return errors;
  }

  for (final (width, scale) in [(320.0, 1.0), (320.0, 2.0), (412.0, 1.3)]) {
    testWidgets(
      'en kötü veriyle ${width.toInt()}dp genişlik, yazı x$scale: taşma yok',
      (tester) async {
        await seedWorstCase(notes, folders);
        final errors = await pumpAndCollect(
          tester,
          width: width,
          textScale: scale,
        );
        if (errors.isNotEmpty) {
          debugPrint('KIRILDI (${width}dp, x$scale):\n${errors.join('\n')}');
        }
        expect(errors, isEmpty);
      },
    );
  }

  testWidgets(
    'yazı x2: sabitlenmiş notun özeti kesilmez, fazla etiket "+N" olur',
    (tester) async {
      await seedWorstCase(notes, folders);
      await pumpAndCollect(tester, width: 320, textScale: 2);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 3000));
      await tester.pumpAndSettle();

      final snippet = find.textContaining('Pazartesi: Fizik');
      // En az bir satır (x2 yazıda ~28px) görünmeli; eskiden 12px'e eziliyordu.
      expect(tester.getSize(snippet).height, greaterThanOrEqualTo(24));
      await tester.scrollUntilVisible(
        find.text('+3'),
        300,
        scrollable: find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('+3'), findsOneWidget);
    },
  );

  testWidgets('tek klasör, tek not: sayı ve boş durumlar doğru', (
    tester,
  ) async {
    await notes.saveNote(testNote(title: 'Tek'));
    await pumpAndCollect(tester, width: 320, textScale: 1);
    expect(find.text('1 not'), findsOneWidget);
  });
}
