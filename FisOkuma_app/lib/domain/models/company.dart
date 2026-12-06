enum BookType {
  balance('Bilanço esası'),
  business('İşletme hesabı'),
  freelance('Serbest meslek');

  const BookType(this.label);
  final String label;
}

/// Mükellef firma. Bulutta [advisorUid] müşavir, [memberUids] mükellef kullanıcıları.
class Company {
  const Company({
    this.id,
    required this.name,
    required this.taxId,
    this.bookType = BookType.balance,
    this.hasCar = false,
    this.advisorUid,
    this.memberUids = const [],
  });

  final String? id;
  final String name;
  final String taxId;
  final BookType bookType;

  /// İşletmeye kayıtlı binek otomobil var mı (%70 gider kuralı).
  final bool hasCar;
  final String? advisorUid;
  final List<String> memberUids;

  Company copyWith({String? id, String? name, String? taxId, BookType? bookType, bool? hasCar}) => Company(
    id: id ?? this.id,
    name: name ?? this.name,
    taxId: taxId ?? this.taxId,
    bookType: bookType ?? this.bookType,
    hasCar: hasCar ?? this.hasCar,
    advisorUid: advisorUid,
    memberUids: memberUids,
  );

  Map<String, Object?> toMap() => {
    'name': name,
    'taxId': taxId,
    'bookType': bookType.name,
    'hasCar': hasCar,
    'advisorUid': advisorUid,
    'memberUids': memberUids,
  };

  factory Company.fromMap(String id, Map<String, Object?> m) => Company(
    id: id,
    name: m['name'] as String? ?? '',
    taxId: m['taxId'] as String? ?? '',
    bookType: BookType.values.where((b) => b.name == m['bookType']).firstOrNull ?? BookType.balance,
    hasCar: m['hasCar'] == true,
    advisorUid: m['advisorUid'] as String?,
    memberUids: [for (final u in (m['memberUids'] as List? ?? const [])) u as String],
  );
}
