import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:staj1_app/data/repositories/folder_repository_local.dart';
import 'package:staj1_app/data/repositories/note_repository_local.dart';
import 'package:staj1_app/data/services/database_service.dart';

import '../testing/fakes.dart';

void main() {
  late DatabaseService database;
  late NoteRepositoryLocal notes;
  late FolderRepositoryLocal folders;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    // Her test temiz, bellekte duran bir veritabanıyla başlar.
    database = DatabaseService(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    await database.open();
    notes = NoteRepositoryLocal(database: database);
    folders = FolderRepositoryLocal(database: database);
  });

  tearDown(() => database.close());

  test('yeni not eklenir, id alır ve geri okunur', () async {
    final saved = await notes.saveNote(testNote(title: 'Alışveriş'));

    expect(saved.id, isNotNull);
    expect(await notes.getNote(saved.id!), saved);
  });

  test('var olan not güncellenir, yeni kayıt oluşmaz', () async {
    final saved = await notes.saveNote(testNote(title: 'Eski'));
    await notes.saveNote(saved.copyWith(title: 'Yeni'));

    final all = await notes.getNotes();
    expect(all, hasLength(1));
    expect(all.single.title, 'Yeni');
  });

  test('notlar en son düzenlenen üstte olacak şekilde sıralanır', () async {
    await notes.saveNote(
      testNote(title: 'Eski', updatedAt: DateTime(2026, 1, 1)),
    );
    await notes.saveNote(
      testNote(title: 'Yeni', updatedAt: DateTime(2026, 6, 1)),
    );

    final titles = (await notes.getNotes()).map((n) => n.title);
    expect(titles, ['Yeni', 'Eski']);
  });

  test('arama Türkçe büyük/küçük harf farkını yok sayar', () async {
    await notes.saveNote(testNote(title: 'İSTANBUL gezisi', content: ''));
    await notes.saveNote(testNote(title: 'Ankara', content: 'ışık'));

    expect(
      (await notes.getNotes(query: 'istanbul')).single.title,
      'İSTANBUL gezisi',
    );
    expect((await notes.getNotes(query: 'IŞIK')).single.title, 'Ankara');
    expect(await notes.getNotes(query: 'izmir'), isEmpty);
  });

  test('klasöre göre filtreler', () async {
    final school = await folders.createFolder('Okul');
    await notes.saveNote(testNote(title: 'Ödev', folderId: school.id));
    await notes.saveNote(testNote(title: 'Market'));

    final inFolder = await notes.getNotes(folderId: school.id);
    expect(inFolder.single.title, 'Ödev');
  });

  test('klasör silinince notları silinmez, klasörsüz kalır', () async {
    final school = await folders.createFolder('Okul');
    final note = await notes.saveNote(testNote(folderId: school.id));

    await folders.deleteFolder(school.id!);

    expect(await folders.getFolders(), isEmpty);
    expect((await notes.getNote(note.id!))!.folderId, isNull);
  });

  test('silinen not aynı id ile geri alınabilir', () async {
    final note = await notes.saveNote(testNote());
    await notes.deleteNote(note.id!);
    expect((await notes.getNote(note.id!))!.deletedAt, isNotNull);

    await notes.restoreNote(note);
    expect((await notes.getNote(note.id!))!.deletedAt, isNull);
  });

  test('klasörler ada göre sıralanır ve yeniden adlandırılabilir', () async {
    final b = await folders.createFolder('  Matematik ');
    await folders.createFolder('Fizik');
    await folders.renameFolder(b.id!, 'Biyoloji');

    final names = (await folders.getFolders()).map((f) => f.name);
    expect(names, ['Biyoloji', 'Fizik']);
  });

  test('değişiklikte dinleyiciler haberdar edilir', () async {
    var calls = 0;
    notes.addListener(() => calls++);
    await notes.saveNote(testNote());
    expect(calls, 1);
  });
}
