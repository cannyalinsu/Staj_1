import 'package:flutter/foundation.dart';

import '../../domain/models/folder.dart';

/// Klasörlere erişimin tek kaynağı.
abstract class FolderRepository extends ChangeNotifier {
  /// Klasörleri ada göre sıralı döndürür.
  Future<List<Folder>> getFolders();

  Future<Folder> createFolder(String name);

  Future<void> renameFolder(int id, String name);

  /// Klasörü siler. İçindeki notlar silinmez, klasörsüz kalır.
  Future<void> deleteFolder(int id);
}
