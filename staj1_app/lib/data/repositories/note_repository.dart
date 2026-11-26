import 'package:flutter/foundation.dart';

import '../../domain/models/note.dart';

/// Notlara erişimin tek kaynağı.
///
/// [ChangeNotifier] olduğu için bir not eklendiğinde/değiştiğinde
/// dinleyen ekranlar (ör. not listesi) kendini otomatik yeniler.
abstract class NoteRepository extends ChangeNotifier {
  /// Notları en son güncellenen en üstte olacak şekilde döndürür.
  ///
  /// [folderId] verilirse sadece o klasördeki notlar,
  /// [query] verilirse başlığında veya içeriğinde geçenler döner.
  Future<List<Note>> getNotes({int? folderId, String query = ''});

  Future<Note?> getNote(int id);

  /// Not yeniyse ekler, değilse günceller. Kaydedilen notu (id'siyle) döndürür.
  Future<Note> saveNote(Note note);

  Future<void> deleteNote(int id);

  /// Silinen bir notu aynı id ile geri koyar ("Geri al" için).
  Future<void> restoreNote(Note note);
}
