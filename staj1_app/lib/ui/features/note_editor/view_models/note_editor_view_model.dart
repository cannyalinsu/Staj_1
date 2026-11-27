import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../data/repositories/folder_repository.dart';
import '../../../../data/repositories/note_repository.dart';
import '../../../../data/services/image_picker_service.dart';
import '../../../../data/services/image_storage_service.dart';
import '../../../../data/services/pdf_picker_service.dart';
import '../../../../domain/models/checklist_item.dart';
import '../../../../domain/models/drawing.dart';
import '../../../../domain/models/folder.dart';
import '../../../../domain/models/note.dart';
import '../../../../domain/models/note_pdf.dart';
import '../../../../utils/search_text.dart';

/// Not düzenleme ekranının durumunu yönetir.
///
/// Yazarken not kısa bir beklemeden sonra otomatik kaydedilir
/// ("Kaydet" butonu yok). Ekrandan çıkarken [close] çağrılmalıdır.
class NoteEditorViewModel extends ChangeNotifier {
  NoteEditorViewModel({
    required this._noteRepository,
    required this._folderRepository,
    required this._imageStorage,
    required this._imagePicker,
    required this._pdfStorage,
    required this._pdfPicker,
    this._noteId,
    this._initialFolderId,
    this._initialTag,
    DateTime Function()? clock,
    this._autosaveDelay = const Duration(milliseconds: 600),
  }) : _clock = clock ?? DateTime.now;

  final NoteRepository _noteRepository;
  final FolderRepository _folderRepository;
  final ImageStorageService _imageStorage;
  final ImagePickerService _imagePicker;
  final PdfStorageService _pdfStorage;
  final PdfPickerService _pdfPicker;
  final int? _noteId;
  final int? _initialFolderId;
  final String? _initialTag;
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

  /// Daha önce kullanılmış etiketler (etiket eklerken öneri olarak).
  List<String> _allTags = const [];
  List<String> get allTags => _allTags;

  Future<void> load() async {
    final now = _clock();
    final results = await (
      _folderRepository.getFolders(),
      _noteId != null ? _noteRepository.getNote(_noteId) : Future.value(null),
      _noteRepository.getTags(),
    ).wait;
    _folders = results.$1;
    _allTags = results.$3;
    if (_noteId != null) {
      _note = results.$2;
      _notFound = _note == null;
    } else {
      _note = Note(
        title: '',
        content: '',
        folderId: _initialFolderId,
        tags: [?normalizeTag(_initialTag ?? '')],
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

  // ---- Hatırlatıcı ----

  /// Hatırlatıcı zamanını ayarlar. `null` hatırlatıcıyı kaldırır.
  void setReminder(DateTime? at) =>
      _edit((n) => n.copyWith(reminderAt: () => at), notify: true);

  // ---- Sabitleme ----

  /// Sabitleme içeriği değiştirmediği için "düzenlenme" tarihini değiştirmez.
  void togglePinned() => _edit(
    (n) => n.copyWith(isPinned: !n.isPinned),
    notify: true,
    touch: false,
  );

  // ---- Yapılacaklar listesi ----

  /// Yeni madde ekler ve kimliğini döndürür (ekran o maddeye odaklanır).
  /// [afterId] verilirse o maddenin hemen altına, yoksa tamamlanmamış
  /// maddelerin sonuna eklenir.
  String addChecklistItem({String? afterId}) {
    final item = ChecklistItem.create();
    _edit((n) {
      final list = [...n.checklist];
      final afterIndex = list.indexWhere((i) => i.id == afterId);
      final index = afterIndex >= 0 ? afterIndex + 1 : _firstDoneIndex(list);
      list.insert(index, item);
      return n.copyWith(checklist: list);
    }, notify: true);
    return item.id;
  }

  /// Yazı değiştikçe çağrılır; metin kutusu zaten güncel olduğu için
  /// ekranı yeniden çizmeye gerek yok.
  void updateChecklistItem(String id, String text) => _edit(
    (n) => n.copyWith(
      checklist: [
        for (final i in n.checklist) i.id == id ? i.copyWith(text: text) : i,
      ],
    ),
  );

  /// Maddeyi işaretler / işareti kaldırır. Tamamlanan madde listenin
  /// sonuna iner; işareti kaldırılan madde tamamlanmamışların sonuna çıkar.
  void toggleChecklistItem(String id) {
    _edit((n) {
      final list = [...n.checklist];
      final index = list.indexWhere((i) => i.id == id);
      if (index < 0) return n;
      final item = list.removeAt(index);
      final toggled = item.copyWith(done: !item.done);
      list.insert(toggled.done ? list.length : _firstDoneIndex(list), toggled);
      return n.copyWith(checklist: list);
    }, notify: true);
  }

  void removeChecklistItem(String id) => _edit(
    (n) => n.copyWith(checklist: n.checklist.where((i) => i.id != id).toList()),
    notify: true,
  );

  /// Sürükle-bırak ile sıralama. [newIndex], öğe yerinden çıkarıldıktan
  /// sonraki listedeki hedef konumdur (onReorderItem böyle verir).
  void reorderChecklist(int oldIndex, int newIndex) {
    _edit((n) {
      final list = [...n.checklist];
      list.insert(newIndex, list.removeAt(oldIndex));
      return n.copyWith(checklist: list);
    }, notify: true);
  }

  static int _firstDoneIndex(List<ChecklistItem> list) {
    final i = list.indexWhere((item) => item.done);
    return i < 0 ? list.length : i;
  }

  // ---- Fotoğraflar ----

  bool _isAddingImage = false;
  bool get isAddingImage => _isAddingImage;

  /// Kamerayı/galeriyi açar, seçilen fotoğrafı uygulama klasörüne kopyalayıp
  /// nota ekler. Kullanıcı vazgeçerse bir şey olmaz. İzin reddi gibi
  /// hatalar ekrana iletilsin diye fırlatılır.
  Future<void> addImage(PhotoSource source) async {
    if (_isAddingImage) return;
    _isAddingImage = true;
    _notify();
    try {
      final path = await _imagePicker.pick(source);
      if (path == null) return;
      final name = await _imageStorage.save(path);
      _edit((n) => n.copyWith(images: [...n.images, name]), notify: true);
    } finally {
      _isAddingImage = false;
      _notify();
    }
  }

  /// Fotoğrafı nottan çıkarır. Dosyanın kendisi uygulama bir sonraki
  /// açılışında temizlenir.
  void removeImage(String name) => _edit(
    (n) => n.copyWith(images: n.images.where((i) => i != name).toList()),
    notify: true,
  );

  // ---- PDF ----

  bool _isAddingPdf = false;
  bool get isAddingPdf => _isAddingPdf;

  /// Dosya seçiciyi açar, seçilen PDF'i uygulama klasörüne kopyalayıp nota
  /// ekler (varsa eskisinin yerine). Vazgeçilirse bir şey olmaz.
  Future<void> attachPdf() async {
    if (_isAddingPdf) return;
    _isAddingPdf = true;
    _notify();
    try {
      final picked = await _pdfPicker.pick();
      if (picked == null) return;
      final file = await _pdfStorage.saveWith('.pdf', picked.writeTo);
      _edit(
        (n) => n.copyWith(
          pdf: () => NotePdf(file: file, title: picked.name),
        ),
        notify: true,
      );
    } finally {
      _isAddingPdf = false;
      _notify();
    }
  }

  /// PDF ekranından dönen güncel hali (sayfa notlarıyla) yazar.
  void setPdf(NotePdf pdf) {
    if (pdf == _note?.pdf) return; // değişiklik yok
    _edit((n) => n.copyWith(pdf: () => pdf), notify: true);
  }

  /// PDF'i nottan çıkarır. Dosya, uygulamanın bir sonraki açılışında temizlenir.
  void removePdf() => _edit((n) => n.copyWith(pdf: () => null), notify: true);

  // ---- Etiketler ----

  void addTag(String raw) {
    final typed = normalizeTag(raw);
    final note = _note;
    if (typed == null || note == null) return;
    // Karşılaştırma Türkçe harflere duyarlı: "SINAV" ile "sınav" aynı etiket.
    // (Dart'ın toLowerCase'i "I"yı "ı"ya değil "i"ye çevirir.)
    bool same(String a) => normalizeForSearch(a) == normalizeForSearch(typed);
    if (note.tags.any(same)) return;
    // Daha önce kullanılmış bir etiketse onun yazımını kullan ("Ödev" / "ödev").
    final tag = _allTags.where(same).firstOrNull ?? typed;
    _edit(
      (n) => n.copyWith(
        tags: [...n.tags, tag]
          ..sort(
            (a, b) => normalizeForSearch(a).compareTo(normalizeForSearch(b)),
          ),
      ),
      notify: true,
    );
  }

  void removeTag(String tag) => _edit(
    (n) => n.copyWith(tags: n.tags.where((t) => t != tag).toList()),
    notify: true,
  );

  // ---- Kaydetme ----

  void _edit(
    Note Function(Note) change, {
    bool notify = false,
    bool touch = true,
  }) {
    final current = _note;
    if (current == null || _closing) return;
    final changed = change(current);
    _note = touch ? changed.copyWith(updatedAt: _clock()) : changed;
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
