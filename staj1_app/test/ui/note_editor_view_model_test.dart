import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staj1_app/data/services/image_picker_service.dart';
import 'package:staj1_app/domain/models/drawing.dart';
import 'package:staj1_app/domain/models/note_pdf.dart';
import 'package:staj1_app/ui/features/note_editor/view_models/note_editor_view_model.dart';

import '../testing/fakes.dart';

void main() {
  late FakeNoteRepository notes;
  late FakeFolderRepository folders;
  late FakeImageStorage images;
  late FakeImagePicker picker;
  late FakePdfStorage pdfs;
  late FakePdfPicker pdfPicker;

  setUp(() {
    notes = FakeNoteRepository();
    folders = FakeFolderRepository();
    images = FakeImageStorage();
    picker = FakeImagePicker();
    pdfs = FakePdfStorage();
    pdfPicker = FakePdfPicker();
  });

  NoteEditorViewModel create({int? noteId, int? folderId, String? tag}) =>
      NoteEditorViewModel(
        noteRepository: notes,
        folderRepository: folders,
        imageStorage: images,
        imagePicker: picker,
        pdfStorage: pdfs,
        pdfPicker: pdfPicker,
        noteId: noteId,
        initialFolderId: folderId,
        initialTag: tag,
      );

  test('yazmayı bırakınca not otomatik kaydedilir', () {
    fakeAsync((async) {
      final vm = create()..load();
      async.flushMicrotasks();

      vm.updateTitle('Toplantı');
      vm.updateContent('Saat 3');
      async.elapse(const Duration(milliseconds: 300));
      expect(notes.notes, isEmpty, reason: 'henüz beklemede');

      async.elapse(const Duration(milliseconds: 400));
      expect(notes.notes.values.single.title, 'Toplantı');
      expect(notes.saveCount, 1, reason: 'iki değişiklik tek kayıtta birleşir');
    });
  });

  test('hızlı değişikliklerde yeni not iki kez eklenmez', () {
    fakeAsync((async) {
      final vm = create()..load();
      async.flushMicrotasks();

      vm.updateTitle('A');
      async.elapse(const Duration(seconds: 1));
      vm.updateTitle('AB');
      vm.close();
      async.flushMicrotasks();

      expect(notes.notes, hasLength(1));
      expect(notes.notes.values.single.title, 'AB');
    });
  });

  test('boş yeni not kapatılınca kaydedilmez', () async {
    final vm = create();
    await vm.load();
    vm.updateTitle('   ');
    await vm.close();

    expect(notes.notes, isEmpty);
  });

  test('içi tamamen silinen eski not kapatılınca silinir', () async {
    final existing = await notes.saveNote(testNote(title: 'X', content: 'Y'));
    final vm = create(noteId: existing.id);
    await vm.load();

    vm.updateTitle('');
    vm.updateContent('');
    await vm.close();

    expect(notes.notes, isEmpty);
  });

  test('klasör içinden açılan yeni not o klasöre ait olur', () async {
    final folder = await folders.createFolder('Okul');
    final vm = create(folderId: folder.id);
    await vm.load();
    vm.updateContent('ödev');
    await vm.close();

    expect(notes.notes.values.single.folderId, folder.id);
  });

  test('olmayan not açılınca notFound olur', () async {
    final vm = create(noteId: 42);
    await vm.load();
    expect(vm.notFound, isTrue);
  });

  test('delete notu siler ve kapatınca tekrar kaydetmez', () async {
    final existing = await notes.saveNote(testNote());
    final vm = create(noteId: existing.id);
    await vm.load();
    vm.updateTitle('değişti');

    await vm.delete();
    await vm.close();

    expect(notes.notes, isEmpty);
  });

  group('el yazısı', () {
    const drawing = Drawing(
      strokes: [
        Stroke(
          tool: StrokeTool.pen,
          color: 0xFF000000,
          width: 0.008,
          points: [Offset(0.1, 0.1), Offset(0.2, 0.2)],
        ),
      ],
      aspectRatio: 1.4,
    );

    test('sadece çizim içeren yeni not kaydedilir', () async {
      final vm = create();
      await vm.load();
      vm.setDrawing(drawing);
      await vm.close();

      expect(notes.notes.values.single.drawing, drawing);
    });

    test('çizim kaldırılınca nottan silinir', () async {
      final existing = await notes.saveNote(
        testNote().copyWith(drawing: () => drawing),
      );
      final vm = create(noteId: existing.id);
      await vm.load();
      vm.setDrawing(null);
      await vm.close();

      expect(notes.notes[existing.id]!.drawing, isNull);
    });

    test('aynı çizim geri gelirse not değişmiş sayılmaz', () async {
      final existing = await notes.saveNote(
        testNote().copyWith(drawing: () => drawing),
      );
      final savesBefore = notes.saveCount;
      final vm = create(noteId: existing.id);
      await vm.load();
      vm.setDrawing(Drawing.fromJson(drawing.toJson()));
      await vm.close();

      expect(notes.saveCount, savesBefore);
    });
  });

  group('yapılacaklar listesi', () {
    test('sadece yapılacak içeren not kaydedilir', () async {
      final vm = create();
      await vm.load();
      final id = vm.addChecklistItem();
      vm.updateChecklistItem(id, 'Süt al');
      await vm.close();

      expect(notes.notes.values.single.checklist.single.text, 'Süt al');
    });

    test('boş maddeler notu dolu saymaz', () async {
      final vm = create();
      await vm.load();
      vm.addChecklistItem();
      await vm.close();

      expect(notes.notes, isEmpty);
    });

    test('tamamlanan madde sona iner, işareti kalkan tamamlanmamışların sonuna çıkar', () async {
      final vm = create();
      await vm.load();
      final a = vm.addChecklistItem();
      final b = vm.addChecklistItem();
      final c = vm.addChecklistItem();
      List<String> order() => vm.note!.checklist.map((i) => i.id).toList();

      vm.toggleChecklistItem(a);
      expect(order(), [b, c, a]);

      vm.toggleChecklistItem(b);
      expect(order(), [c, a, b]);

      vm.toggleChecklistItem(a);
      expect(order(), [
        c,
        a,
        b,
      ], reason: 'a, tamamlanmamışların (c) arkasına döner');
      expect(vm.note!.checklistDone, 1);
    });

    test('yeni madde tamamlanmışların üstüne, ya da istenen maddenin altına eklenir', () async {
      final vm = create();
      await vm.load();
      final a = vm.addChecklistItem();
      final b = vm.addChecklistItem();
      vm.toggleChecklistItem(b);

      final c = vm.addChecklistItem();
      final d = vm.addChecklistItem(afterId: a);

      expect(vm.note!.checklist.map((i) => i.id), [a, d, c, b]);
    });

    test('sürükleyerek sıralama ve silme', () async {
      final vm = create();
      await vm.load();
      final a = vm.addChecklistItem();
      final b = vm.addChecklistItem();
      final c = vm.addChecklistItem();

      vm.reorderChecklist(0, 2); // a en sona
      expect(vm.note!.checklist.map((i) => i.id), [b, c, a]);

      vm.removeChecklistItem(c);
      expect(vm.note!.checklist.map((i) => i.id), [b, a]);
    });
  });

  group('fotoğraflar', () {
    test('seçilen fotoğraf kopyalanıp nota eklenir', () async {
      final vm = create();
      await vm.load();
      await vm.addImage(PhotoSource.camera);
      await vm.close();

      expect(picker.requests, [PhotoSource.camera]);
      expect(notes.notes.values.single.images, images.saved);
    });

    test('kullanıcı vazgeçerse bir şey eklenmez', () async {
      picker.nextPath = null;
      final vm = create();
      await vm.load();
      await vm.addImage(PhotoSource.gallery);

      expect(vm.note!.images, isEmpty);
      expect(vm.isAddingImage, isFalse);
    });

    test('izin reddi gibi hatalar ekrana iletilir', () async {
      picker.error = Exception('access_denied');
      final vm = create();
      await vm.load();

      await expectLater(vm.addImage(PhotoSource.camera), throwsException);
      expect(vm.isAddingImage, isFalse);
    });

    test('fotoğraf kaldırılır', () async {
      final existing = await notes.saveNote(
        testNote().copyWith(images: ['a.jpg', 'b.jpg']),
      );
      final vm = create(noteId: existing.id);
      await vm.load();
      vm.removeImage('a.jpg');
      await vm.close();

      expect(notes.notes[existing.id]!.images, ['b.jpg']);
    });
  });

  group('etiketler', () {
    test('eklenir, sadeleştirilir, sıralanır ve tekrar edilmez', () async {
      final vm = create();
      await vm.load();
      vm.addTag('#  sınav ');
      vm.addTag('Ödev');
      vm.addTag('SINAV');
      vm.addTag('   ');

      expect(vm.note!.tags, ['sınav', 'Ödev']);
    });

    test('daha önce kullanılan etiketin yazımı korunur', () async {
      await notes.saveNote(testNote().copyWith(tags: ['Ödev']));
      final vm = create();
      await vm.load();
      vm.addTag('ödev');
      expect(vm.note!.tags, ['Ödev']);
    });

    test('kaldırılır', () async {
      final vm = create();
      await vm.load();
      vm.addTag('a');
      vm.addTag('b');
      vm.removeTag('a');

      expect(vm.note!.tags, ['b']);
    });

    test('etiket görünümünden açılan yeni not o etiketle başlar', () async {
      final vm = create(tag: 'ödev');
      await vm.load();
      expect(vm.note!.tags, ['ödev']);
    });

    test('daha önce kullanılan etiketler öneri olarak yüklenir', () async {
      await notes.saveNote(testNote().copyWith(tags: ['fizik', 'kimya']));
      final vm = create();
      await vm.load();
      expect(vm.allTags, ['fizik', 'kimya']);
    });
  });

  group('PDF', () {
    test('seçilen PDF kopyalanıp adıyla nota eklenir', () async {
      final vm = create();
      await vm.load();
      await vm.attachPdf();
      await vm.close();

      final pdf = notes.notes.values.single.pdf!;
      expect(pdf.title, 'Ders notları.pdf');
      expect(pdf.file, pdfs.saved.single);
    });

    test('vazgeçilirse PDF eklenmez', () async {
      pdfPicker.nextName = null;
      final vm = create();
      await vm.load();
      await vm.attachPdf();

      expect(vm.note!.pdf, isNull);
      expect(vm.isAddingPdf, isFalse);
    });

    test('PDF ekranından aynı haliyle dönülürse not kaydedilmez', () async {
      final existing = await notes.saveNote(
        testNote().copyWith(
          pdf: () => const NotePdf(file: 'a.pdf', title: 'A'),
        ),
      );
      final saves = notes.saveCount;
      final vm = create(noteId: existing.id);
      await vm.load();
      vm.setPdf(const NotePdf(file: 'a.pdf', title: 'A'));
      await vm.close();

      expect(notes.saveCount, saves);
    });

    test('PDF kaldırılır', () async {
      final existing = await notes.saveNote(
        testNote().copyWith(
          pdf: () => const NotePdf(file: 'a.pdf', title: 'A'),
        ),
      );
      final vm = create(noteId: existing.id);
      await vm.load();
      vm.removePdf();
      await vm.close();

      expect(notes.notes[existing.id]!.pdf, isNull);
    });
  });

  test('sabitleme düzenlenme tarihini değiştirmez', () async {
    final existing = await notes.saveNote(
      testNote(updatedAt: DateTime(2026, 1, 1)),
    );
    final vm = create(noteId: existing.id);
    await vm.load();
    vm.togglePinned();
    await vm.close();

    final saved = notes.notes[existing.id]!;
    expect(saved.isPinned, isTrue);
    expect(saved.updatedAt, DateTime(2026, 1, 1));
  });
}
