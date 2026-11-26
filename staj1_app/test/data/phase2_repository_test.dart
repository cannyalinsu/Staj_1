import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:staj1_app/data/repositories/note_repository_local.dart';
import 'package:staj1_app/data/services/database_service.dart';
import 'package:staj1_app/domain/models/checklist_item.dart';
import 'package:staj1_app/domain/models/drawing.dart';
import 'package:staj1_app/domain/models/note_pdf.dart';

import '../testing/fakes.dart';

/// Sabitleme, yapılacaklar, fotoğraflar ve etiketlerin veritabanı testleri.
void main() {
  late DatabaseService database;
  late NoteRepositoryLocal notes;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    database = DatabaseService(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    await database.open();
    notes = NoteRepositoryLocal(database: database);
  });

  tearDown(() => database.close());

  test('sabitlenmiş notlar, daha yeni notlardan bile önce gelir', () async {
    await notes.saveNote(
      testNote(
        title: 'Eski ama sabit',
        updatedAt: DateTime(2026, 1, 1),
      ).copyWith(isPinned: true),
    );
    await notes.saveNote(
      testNote(title: 'Yeni', updatedAt: DateTime(2026, 6, 1)),
    );

    final titles = (await notes.getNotes()).map((n) => n.title);
    expect(titles, ['Eski ama sabit', 'Yeni']);
  });

  test('yapılacaklar ve fotoğraflar saklanıp aynen okunur', () async {
    const items = [
      ChecklistItem(id: 'a', text: 'Süt'),
      ChecklistItem(id: 'b', text: 'Ekmek', done: true),
    ];
    final saved = await notes.saveNote(
      testNote().copyWith(checklist: items, images: ['1.jpg', '2.jpg']),
    );

    final loaded = (await notes.getNote(saved.id!))!;
    expect(loaded.checklist, items);
    expect(loaded.images, ['1.jpg', '2.jpg']);
    expect(await notes.getAllImageNames(), {'1.jpg', '2.jpg'});
  });

  test('arama yapılacak maddelerinde ve etiketlerde de çalışır', () async {
    await notes.saveNote(
      testNote(title: 'A', content: '').copyWith(
        checklist: const [ChecklistItem(id: 'x', text: 'Fatura öde')],
      ),
    );
    await notes.saveNote(
      testNote(title: 'B', content: '').copyWith(tags: ['İşler']),
    );

    expect((await notes.getNotes(query: 'fatura')).single.title, 'A');
    expect((await notes.getNotes(query: 'işler')).single.title, 'B');
  });

  test('PDF ve sayfa notları saklanır; PDF adıyla aranabilir', () async {
    const pdf = NotePdf(
      file: 'f.pdf',
      title: 'Termodinamik.pdf',
      annotations: {
        2: Drawing(
          strokes: [
            Stroke(
              tool: StrokeTool.pen,
              color: 0,
              width: 0.01,
              points: [Offset(0.1, 0.2)],
            ),
          ],
          aspectRatio: 1.4142,
          paper: PaperStyle.blank,
        ),
      },
    );
    final saved = await notes.saveNote(
      testNote(title: 'Fizik').copyWith(pdf: () => pdf),
    );

    expect((await notes.getNote(saved.id!))!.pdf, pdf);
    expect(await notes.getAllPdfNames(), {'f.pdf'});
    expect((await notes.getNotes(query: 'termo')).single.title, 'Fizik');
  });

  group('etiketler', () {
    test('kaydedilir, listelenir ve filtrelenir', () async {
      await notes.saveNote(
        testNote(title: 'Ödev 1').copyWith(tags: ['ödev', 'matematik']),
      );
      await notes.saveNote(testNote(title: 'Ödev 2').copyWith(tags: ['ödev']));
      await notes.saveNote(testNote(title: 'Market'));

      expect(await notes.getTags(), ['matematik', 'ödev']);
      final filtered = (await notes.getNotes(tag: 'ödev'))
          .map((n) => n.title)
          .toSet();
      expect(filtered, {'Ödev 1', 'Ödev 2'});
    });

    test(
      'baştaki # ve fazla boşluklar temizlenir, aynı etiket iki kez eklenmez',
      () async {
        final saved = await notes.saveNote(
          testNote().copyWith(tags: ['#sınav ', 'sınav']),
        );

        expect((await notes.getNote(saved.id!))!.tags, ['sınav']);
      },
    );

    test('hiçbir notta kalmayan etiket listeden düşer', () async {
      final note = await notes.saveNote(testNote().copyWith(tags: ['geçici']));
      await notes.saveNote(note.copyWith(tags: []));

      expect(await notes.getTags(), isEmpty);
    });

    test('silinen not geri alınınca etiketleri de geri gelir', () async {
      final note = await notes.saveNote(testNote().copyWith(tags: ['ödev']));
      await notes.deleteNote(note.id!);
      expect(await notes.getTags(), isEmpty);

      await notes.restoreNote(note);
      expect((await notes.getNote(note.id!))!.tags, ['ödev']);
    });

    test('yeniden adlandırma', () async {
      final note = await notes.saveNote(testNote().copyWith(tags: ['odev']));
      await notes.renameTag('odev', 'ödev');

      expect((await notes.getNote(note.id!))!.tags, ['ödev']);
    });

    test('var olan bir ada yeniden adlandırınca iki etiket birleşir', () async {
      final a = await notes.saveNote(
        testNote(title: 'A').copyWith(tags: ['okul']),
      );
      final b = await notes.saveNote(
        testNote(title: 'B').copyWith(tags: ['ders', 'okul']),
      );
      await notes.renameTag('ders', 'okul');

      expect(await notes.getTags(), ['okul']);
      expect((await notes.getNote(a.id!))!.tags, ['okul']);
      expect((await notes.getNote(b.id!))!.tags, ['okul']);
    });

    test('etiket silinince notlar kalır, etiket kalkar', () async {
      final note = await notes.saveNote(
        testNote().copyWith(tags: ['ödev', 'okul']),
      );
      await notes.deleteTag('ödev');

      expect((await notes.getNote(note.id!))!.tags, ['okul']);
    });
  });
}
