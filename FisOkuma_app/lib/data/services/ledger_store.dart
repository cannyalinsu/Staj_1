import 'dart:typed_data';

import '../../domain/models/asset.dart';
import '../../domain/models/company.dart';
import '../../domain/models/document.dart';

/// Firma altındaki genel kayıt türleri (bulutta alt koleksiyon adı).
const recordKinds = ['employees', 'moves'];

/// Kalıcı depo: bu telefonda (sqflite) ya da bulutta (Firestore).
/// Kayıtların kimliği çağıran tarafta verilir; depo yalnız yazar.
abstract class LedgerStore {
  /// Başka cihazdan gelen değişiklikler. Yerel depoda hiç olay gelmez.
  Stream<void> get changes;

  Future<List<Company>> companies();
  Future<void> saveCompany(Company c);

  /// Firmayı ve altındaki her şeyi siler (belgeler, görseller, demirbaş, personel, cari).
  Future<void> deleteCompany(String id);
  Future<List<Doc>> docs();
  /// Kaydeder; kaydın kimliğini döndürür (sunucu yeni belgeye kendi kimliğini verebilir).
  Future<String> saveDoc(Doc d);
  Future<void> deleteDoc(Doc d);
  Future<List<Asset>> assets();
  Future<void> saveAsset(Asset a);
  Future<void> deleteAsset(Asset a);
  /// Firma alt kayıtları ([recordKinds]): personel, cari hareketler. Her harita 'companyId' taşır.
  Future<List<(String, Map<String, Object?>)>> records(String kind);
  Future<void> saveRecord(String kind, String id, Map<String, Object?> data);
  Future<void> deleteRecord(String kind, String companyId, String id);
  Future<Map<String, String>> settings();
  Future<void> setSetting(String key, String? value);

  /// Bu cihazda dosyası olmayan belge görüntüsü (yalnız bulut).
  Future<Uint8List?> image(Doc d);
  Future<void> clear();
  Future<void> close();
}
