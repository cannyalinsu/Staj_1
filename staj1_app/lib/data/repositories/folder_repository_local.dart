import '../../domain/models/folder.dart';
import '../services/database_service.dart';
import 'folder_repository.dart';

/// [FolderRepository]'nin cihazdaki SQLite veritabanını kullanan hali.
class FolderRepositoryLocal extends FolderRepository {
  FolderRepositoryLocal({required this._database});

  final DatabaseService _database;

  @override
  Future<List<Folder>> getFolders() async {
    final rows = await _database.db.query(
      'folders',
      orderBy: 'name COLLATE NOCASE',
    );
    return rows
        .map(
          (row) => Folder(
            id: row['id'] as int,
            name: row['name'] as String,
            createdAt: DateTime.fromMillisecondsSinceEpoch(
              row['created_at'] as int,
            ),
          ),
        )
        .toList();
  }

  @override
  Future<Folder> createFolder(String name) async {
    final folder = Folder(name: name.trim(), createdAt: DateTime.now());
    final id = await _database.db.insert('folders', {
      'name': folder.name,
      'created_at': folder.createdAt.millisecondsSinceEpoch,
    });
    notifyListeners();
    return folder.copyWith(id: id);
  }

  @override
  Future<void> renameFolder(int id, String name) async {
    await _database.db.update(
      'folders',
      {'name': name.trim()},
      where: 'id = ?',
      whereArgs: [id],
    );
    notifyListeners();
  }

  @override
  Future<void> deleteFolder(int id) async {
    // Tablodaki "ON DELETE SET NULL" sayesinde içindeki notlar klasörsüz kalır.
    await _database.db.delete('folders', where: 'id = ?', whereArgs: [id]);
    notifyListeners();
  }
}
