enum BookType {
  balance('Bilanço esası'),
  business('İşletme hesabı'),
  freelance('Serbest meslek');

  const BookType(this.label);
  final String label;
}

/// Mükellef firma.
class Company {
  const Company({
    this.id,
    required this.name,
    required this.taxId,
    this.bookType = BookType.balance,
    this.hasCar = false,
  });

  final int? id;
  final String name;
  final String taxId;
  final BookType bookType;

  /// İşletmeye kayıtlı binek otomobil var mı (%70 gider kuralı).
  final bool hasCar;

  Company copyWith({String? name, String? taxId, BookType? bookType, bool? hasCar}) => Company(
    id: id,
    name: name ?? this.name,
    taxId: taxId ?? this.taxId,
    bookType: bookType ?? this.bookType,
    hasCar: hasCar ?? this.hasCar,
  );
}
