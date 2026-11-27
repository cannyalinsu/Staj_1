import 'package:flutter/foundation.dart' show listEquals;

import 'checklist_item.dart';
import 'drawing.dart';
import 'note_pdf.dart';

/// Bir not. Değiştirilemez (immutable) bir sınıftır: güncellemek için
/// [copyWith] ile yeni bir kopya oluşturulur.
class Note {
  const Note({
    this.id,
    required this.title,
    required this.content,
    this.folderId,
    this.drawing,
    this.checklist = const [],
    this.images = const [],
    this.tags = const [],
    this.pdf,
    this.isPinned = false,
    this.deletedAt,
    this.reminderAt,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Veritabanı kimliği. Henüz kaydedilmemiş notlarda `null`.
  final int? id;
  final String title;
  final String content;

  /// Notun bulunduğu klasör. Klasörsüz notlarda `null`.
  final int? folderId;

  /// Nota eklenmiş el yazısı / çizim. Yoksa `null`.
  final Drawing? drawing;

  /// Yapılacaklar listesi maddeleri (gösterilme sırasıyla).
  final List<ChecklistItem> checklist;

  /// Nota eklenmiş fotoğrafların dosya adları (uygulama klasöründe).
  final List<String> images;

  /// Etiketler (# olmadan, alfabetik).
  final List<String> tags;

  /// Nota eklenmiş PDF ve sayfa üstü notları. Yoksa `null`.
  final NotePdf? pdf;

  /// Listenin en üstüne sabitlenmiş mi?
  final bool isPinned;

  /// Çöp kutusuna atıldığı an. `null` ise not çöpte değildir.
  final DateTime? deletedAt;

  /// Hatırlatıcı zamanı. Yoksa `null`.
  final DateTime? reminderAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Hiçbir içerik yoksa not kaydedilmeye değmez.
  bool get isEmpty =>
      title.trim().isEmpty &&
      content.trim().isEmpty &&
      (drawing == null || drawing!.isEmpty) &&
      checklist.every((i) => i.text.trim().isEmpty) &&
      images.isEmpty &&
      pdf == null;

  int get checklistDone => checklist.where((i) => i.done).length;

  Note copyWith({
    int? id,
    String? title,
    String? content,
    int? Function()? folderId,
    Drawing? Function()? drawing,
    List<ChecklistItem>? checklist,
    List<String>? images,
    List<String>? tags,
    NotePdf? Function()? pdf,
    bool? isPinned,
    DateTime? Function()? deletedAt,
    DateTime? Function()? reminderAt,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Note(
      id: id ?? this.id,
      title: title ?? this.title,
      content: content ?? this.content,
      // folderId ve drawing `null` olabildiği için fonksiyon olarak alınıyor:
      // copyWith(folderId: () => null) klasörü kaldırır.
      folderId: folderId != null ? folderId() : this.folderId,
      drawing: drawing != null ? drawing() : this.drawing,
      checklist: checklist ?? this.checklist,
      images: images ?? this.images,
      tags: tags ?? this.tags,
      pdf: pdf != null ? pdf() : this.pdf,
      isPinned: isPinned ?? this.isPinned,
      deletedAt: deletedAt != null ? deletedAt() : this.deletedAt,
      reminderAt: reminderAt != null ? reminderAt() : this.reminderAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Note &&
      other.id == id &&
      other.title == title &&
      other.content == content &&
      other.folderId == folderId &&
      other.drawing == drawing &&
      listEquals(other.checklist, checklist) &&
      listEquals(other.images, images) &&
      listEquals(other.tags, tags) &&
      other.pdf == pdf &&
      other.isPinned == isPinned &&
      other.deletedAt == deletedAt &&
      other.reminderAt == reminderAt &&
      other.createdAt == createdAt &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(
    id,
    title,
    content,
    folderId,
    drawing,
    Object.hashAll(checklist),
    Object.hashAll(images),
    Object.hashAll(tags),
    pdf,
    isPinned,
    deletedAt,
    reminderAt,
    createdAt,
    updatedAt,
  );
}

/// Etiket adını sadeleştirir: baştaki '#' ve fazla boşluklar atılır.
/// Geçersizse (boşsa) `null`.
String? normalizeTag(String raw) {
  final cleaned = raw
      .trim()
      .replaceFirst(RegExp(r'^#+'), '')
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ');
  return cleaned.isEmpty ? null : cleaned;
}
