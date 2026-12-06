import 'dart:typed_data';

import '../../domain/models/asset.dart';
import '../../domain/models/company.dart';
import '../../domain/models/document.dart';

/// Kalıcı depo: bu telefonda (sqflite) ya da bulutta (Firestore).
/// Kayıtların kimliği çağıran tarafta verilir; depo yalnız yazar.
abstract class LedgerStore {
  /// Başka cihazdan gelen değişiklikler. Yerel depoda hiç olay gelmez.
  Stream<void> get changes;

  Future<List<Company>> companies();
  Future<void> saveCompany(Company c);
  Future<List<Doc>> docs();
  Future<void> saveDoc(Doc d);
  Future<void> deleteDoc(Doc d);
  Future<List<Asset>> assets();
  Future<void> saveAsset(Asset a);
  Future<void> deleteAsset(Asset a);
  Future<Map<String, String>> settings();
  Future<void> setSetting(String key, String? value);

  /// Bu cihazda dosyası olmayan belge görüntüsü (yalnız bulut).
  Future<Uint8List?> image(Doc d);
  Future<void> clear();
  Future<void> close();
}
