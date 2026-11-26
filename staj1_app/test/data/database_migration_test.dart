import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:staj1_app/data/repositories/note_repository_local.dart';
import 'package:staj1_app/data/services/database_service.dart';
import 'package:staj1_app/domain/models/drawing.dart';

import '../testing/fakes.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  late Directory tempDir;
  late String dbPath;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('notes_db_test');
    dbPath = p.join(tempDir.path, 'notes.db');
  });

  tearDown(() => tempDir.delete(recursive: true));

  test(
    'sürüm 1 veritabanı notları kaybetmeden sürüm 2\'ye yükseltilir',
    () async {
      // 1) Uygulamanın ilk sürümündeki tablo yapısıyla bir veritabanı oluştur.
      final v1 = await databaseFactoryFfi.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, _) async {
            await db.execute(
              'CREATE TABLE folders (id INTEGER PRIMARY KEY AUTOINCREMENT, '
              'name TEXT NOT NULL, created_at INTEGER NOT NULL)',
            );
            await db.execute(
              'CREATE TABLE notes (id INTEGER PRIMARY KEY AUTOINCREMENT, '
              'title TEXT NOT NULL, content TEXT NOT NULL, '
              'folder_id INTEGER REFERENCES folders(id) ON DELETE SET NULL, '
              'created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)',
            );
          },
        ),
      );
      await v1.insert('notes', {
        'title': 'Eski not',
        'content': 'güncellemeden önce yazıldı',
        'created_at': 0,
        'updated_at': 0,
      });
      await v1.close();

      // 2) Yeni sürümle aç: onUpgrade çalışmalı.
      final database = DatabaseService(
        factory: databaseFactoryFfi,
        path: dbPath,
      );
      await database.open();
      addTearDown(database.close);
      final notes = NoteRepositoryLocal(database: database);

      expect(await database.db.getVersion(), DatabaseService.version);
      final old = (await notes.getNotes()).single;
      expect(old.title, 'Eski not');
      expect(old.drawing, isNull);

      // 3) Yeni sütun kullanılabilir olmalı.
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
      await notes.saveNote(old.copyWith(drawing: () => drawing));
      expect((await notes.getNote(old.id!))!.drawing, drawing);
    },
  );

  test('yeni kurulumda çizimli not kaydedilip okunur', () async {
    final database = DatabaseService(factory: databaseFactoryFfi, path: dbPath);
    await database.open();
    addTearDown(database.close);
    final notes = NoteRepositoryLocal(database: database);

    const drawing = Drawing(
      strokes: [
        Stroke(
          tool: StrokeTool.highlighter,
          color: 0xFFFFD600,
          width: 0.035,
          points: [Offset(0.3, 0.4)],
        ),
      ],
      aspectRatio: 1.2,
    );
    final saved = await notes.saveNote(
      testNote().copyWith(drawing: () => drawing),
    );

    expect((await notes.getNote(saved.id!))!.drawing, drawing);
  });
}
