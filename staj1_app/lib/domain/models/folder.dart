/// Notları gruplamak için kullanılan klasör.
class Folder {
  const Folder({this.id, required this.name, required this.createdAt});

  final int? id;
  final String name;
  final DateTime createdAt;

  Folder copyWith({int? id, String? name}) {
    return Folder(
      id: id ?? this.id,
      name: name ?? this.name,
      createdAt: createdAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Folder &&
      other.id == id &&
      other.name == name &&
      other.createdAt == createdAt;

  @override
  int get hashCode => Object.hash(id, name, createdAt);
}
