import '../../domain/models/company.dart';
import '../../domain/models/document.dart';

/// Kalıcı depo. Aşama 1'de sqflite, aşama 2'de Firestore.
abstract class LedgerStore {
  Future<List<Company>> companies();
  Future<int> saveCompany(Company c);
  Future<List<Doc>> docs();
  Future<int> saveDoc(Doc d);
  Future<void> deleteDoc(int id);
  Future<Map<String, String>> settings();
  Future<void> setSetting(String key, String? value);
  Future<void> clear();
}
