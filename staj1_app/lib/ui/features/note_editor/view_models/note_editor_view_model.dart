import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../data/repositories/folder_repository.dart';
import '../../../../data/repositories/note_repository.dart';
import '../../../../domain/models/drawing.dart';
import '../../../../domain/models/folder.dart';
import '../../../../domain/models/note.dart';

/// Not düzenleme ekranının durumunu yönetir.
///
/// Yazarken not kısa bir beklemeden sonra otomatik kaydedilir
/// ("Kaydet" butonu yok). Ekrandan çıkarken [close] çağrılmalıdır.
class NoteEditorViewModel extends ChangeNotifier {
  NoteEditorViewModel({
    required this._noteRepository,
    required this._folderRepository,
    this._noteId,
    this._initialFolderId,
    DateTime Function()? clock,
    this._autosaveDelay = const Duration(milliseconds: 600),
  }) : _clock = clock ?? DateTime.now;

  final NoteRepository _noteRepository;
  final FolderRepository _folderRepository;
  final int? _noteId;
  final int? _initialFolderId;
  final DateTime Function() _clock;
  final Duration _autosaveDelay;

  Note? _note;

  /// Düzenlenen not. [load] bitene kadar `null`.
  Note? get note => _note;

  List<Folder> _folders = const [];
  List<Folder> get folders => _folders;

  bool _isLoading = true;
  bool get isLoading => _isLoading;

  /// Açılmak istenen not bulunamadı (ör. silinmiş).
  bool _notFound = false;
  bool get notFound => _notFound;

  bool get isNew => _note?.id == null;

  Timer? _autosaveTimer;
  bool _dirty = false;
  bool _closing = false;
  bool _disposed = false;

  /// Kayıtlar sırayla yapılsın diye zincirleniyor. Aksi halde yeni bir
  /// not için iki kayıt aynı anda çalışıp notu iki kez ekleyebilirdi.
  Future<void> _saveChain = Future.value();

  Future<void> load() async {
    final now = _clock();
    final results = await (
      _folderRepository.getFolders(),
      _noteId != null ? _noteRepository.getNote(_noteId) : Future.value(null),
    ).wait;
    _folders = results.$1;
    if (_noteId != null) {
      _note = results.$2;
      _notFound = _note == null;
    } else {
      _note = Note(
        title: '',
        content: '',
        folderId: _initialFolderId,
        createdAt: now,
        updatedAt: now,
      );
    }
    _isLoading = false;
    _notify();
  }

  void updateTitle(String title) => _edit((n) => n.copyWith(title: title));

  void updateContent(String content) =>
      _edit((n) => n.copyWith(content: content));

  void setFolder(int? folderId) =>
      _edit((n) => n.copyWith(folderId: () => folderId), notify: true);

  /// Çizim ekranından dönen sonucu nota yazar. `null` çizimi kaldırır.
  void setDrawing(Drawing? drawing) {
    if (drawing == _note?.drawing) return; // değişiklik yok
    _edit((n) => n.copyWith(drawing: () => drawing), notify: true);
  }

  void _edit(Note Function(Note) change, {bool notify = false}) {
    final current = _note;
    if (current == null || _closing) return;
    _note = change(current).copyWith(updatedAt: _clock());
    _dirty = true;
    _autosaveTimer?.cancel();
    _autosaveTimer = Timer(_autosaveDelay, _save);
    if (notify) _notify();
  }

  /// Bekleyen değişiklikleri kaydeder.
  Future<void> _save() {
    _autosaveTimer?.cancel();
    _saveChain = _saveChain.then((_) async {
      final note = _note;
      if (!_dirty || note == null) return;
      // Hiç yazılmamış yeni bir notu kaydetmeye gerek yok.
      if (note.isEmpty && note.id == null) return;
      _dirty = false;
      final saved = await _noteRepository.saveNote(note);
      // Kayıt sürerken kullanıcı yazmaya devam etmiş olabilir; sadece id'yi al.
      _note = _note?.copyWith(id: saved.id);
    });
    return _saveChain;
  }

  /// Notu siler. Ekran bundan sonra kapatılmalıdır.
  Future<void> delete() async {
    _autosaveTimer?.cancel();
    _dirty = false;
    await _saveChain;
    final id = _note?.id;
    if (id != null) await _noteRepository.deleteNote(id);
    _note = null;
  }

  /// Ekran kapanırken çağrılır: son değişiklikleri kaydeder ve tamamen
  /// boşaltılmış eski bir notu siler. Bittikten sonra [dispose] çağrılmalıdır.
  Future<void> close() async {
    if (_closing) return;
    _closing = true;
    await _save();
    final note = _note;
    if (note != null && note.id != null && note.isEmpty) {
      await _noteRepository.deleteNote(note.id!);
    }
  }

  void _notify() {
    if (!_closing && !_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _autosaveTimer?.cancel();
    super.dispose();
  }
}
