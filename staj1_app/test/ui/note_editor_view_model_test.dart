import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staj1_app/domain/models/drawing.dart';
import 'package:staj1_app/ui/features/note_editor/view_models/note_editor_view_model.dart';

import '../testing/fakes.dart';

void main() {
  late FakeNoteRepository notes;
  late FakeFolderRepository folders;

  setUp(() {
    notes = FakeNoteRepository();
    folders = FakeFolderRepository();
  });

  NoteEditorViewModel create({int? noteId, int? folderId}) => NoteEditorViewModel(
        noteRepository: notes,
        folderRepository: folders,
        noteId: noteId,
        initialFolderId: folderId,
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
}
