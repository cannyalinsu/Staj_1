import 'package:flutter/foundation.dart';

import '../../../../data/repositories/note_repository.dart';
import '../../../../domain/models/note.dart';

/// Çöp kutusu ekranının durumu: silinen notları listeler, geri getirir
/// ya da kalıcı siler.
class TrashViewModel extends ChangeNotifier {
  TrashViewModel({required this._repository}) {
    _repository.addListener(load);
  }

  /// Çöpteki notlar kaç gün saklanır.
  static const retentionDays = 30;

  final NoteRepository _repository;

  List<Note> _notes = const [];
  List<Note> get notes => _notes;

  bool _isLoading = true;
  bool get isLoading => _isLoading;

  bool _disposed = false;

  Future<void> load() async {
    final notes = await _repository.getTrashedNotes();
    if (_disposed) return;
    _notes = notes;
    _isLoading = false;
    notifyListeners();
  }

  /// Notun kalıcı silinmesine kalan gün (en az 0).
  static int daysLeft(Note note, {DateTime? now}) {
    final deleted = note.deletedAt;
    if (deleted == null) return retentionDays;
    final passed = (now ?? DateTime.now()).difference(deleted).inDays;
    return (retentionDays - passed).clamp(0, retentionDays);
  }

  Future<void> restore(Note note) => _repository.restoreNote(note);

  Future<void> deleteForever(Note note) =>
      _repository.deleteNotePermanently(note.id!);

  Future<void> emptyTrash() => _repository.emptyTrash();

  @override
  void dispose() {
    _disposed = true;
    _repository.removeListener(load);
    super.dispose();
  }
}
