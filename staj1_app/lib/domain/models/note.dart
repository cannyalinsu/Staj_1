/// Bir not. Değiştirilemez (immutable) bir sınıftır: güncellemek için
/// [copyWith] ile yeni bir kopya oluşturulur.
class Note {
  const Note({
    this.id,
    required this.title,
    required this.content,
    this.folderId,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Veritabanı kimliği. Henüz kaydedilmemiş notlarda `null`.
  final int? id;
  final String title;
  final String content;

  /// Notun bulunduğu klasör. Klasörsüz notlarda `null`.
  final int? folderId;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Başlık ve içerik boşsa not kaydedilmeye değmez.
  bool get isEmpty => title.trim().isEmpty && content.trim().isEmpty;

  Note copyWith({
    int? id,
    String? title,
    String? content,
    int? Function()? folderId,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Note(
      id: id ?? this.id,
      title: title ?? this.title,
      content: content ?? this.content,
      // folderId `null` olabildiği için fonksiyon olarak alınıyor:
      // copyWith(folderId: () => null) klasörü kaldırır.
      folderId: folderId != null ? folderId() : this.folderId,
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
      other.createdAt == createdAt &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode =>
      Object.hash(id, title, content, folderId, createdAt, updatedAt);
}
