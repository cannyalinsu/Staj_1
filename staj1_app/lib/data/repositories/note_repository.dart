import 'package:flutter/foundation.dart';

import '../../domain/models/note.dart';

/// Notlara erişimin tek kaynağı.
///
/// [ChangeNotifier] olduğu için bir not eklendiğinde/değiştiğinde
/// dinleyen ekranlar (ör. not listesi) kendini otomatik yeniler.
abstract class NoteRepository extends ChangeNotifier {
  /// Notları döndürür: önce sabitlenmişler, sonra en son güncellenenler.
  ///
  /// [folderId] verilirse sadece o klasördeki, [tag] verilirse o etiketi
  /// taşıyan notlar; [query] verilirse başlığında, içeriğinde, yapılacak
  /// maddelerinde veya etiketlerinde geçenler döner.
  Future<List<Note>> getNotes({int? folderId, String? tag, String query = ''});

  Future<Note?> getNote(int id);

  /// Not yeniyse ekler, değilse günceller. Kaydedilen notu (id'siyle) döndürür.
  Future<Note> saveNote(Note note);

  Future<void> deleteNote(int id);

  /// Silinen bir notu aynı id ile geri koyar ("Geri al" için).
  Future<void> restoreNote(Note note);

  /// Çöp kutusundaki notlar, en son atılan en üstte.
  Future<List<Note>> getTrashedNotes();

  /// Notu çöpten de siler (geri alınamaz).
  Future<void> deleteNotePermanently(int id);

  Future<void> emptyTrash();

  /// [maxAge]'den eski çöp notlarını kalıcı siler; silinen not sayısını döndürür.
  Future<int> purgeExpiredTrash({Duration maxAge = const Duration(days: 30)});

  /// En az bir notta kullanılan etiketler, alfabetik.
  Future<List<String>> getTags();

  /// Etiketi yeniden adlandırır. Yeni ad zaten varsa iki etiket birleşir.
  Future<void> renameTag(String from, String to);

  /// Etiketi tüm notlardan kaldırır (notlar silinmez).
  Future<void> deleteTag(String name);

  /// Notlarda kullanılan tüm fotoğraf dosya adları. Uygulama açılırken
  /// artık hiçbir nota ait olmayan dosyaları temizlemek için kullanılır.
  Future<Set<String>> getAllImageNames();

  /// Notlarda kullanılan tüm PDF dosya adları (artık dosya temizliği için).
  Future<Set<String>> getAllPdfNames();
}
