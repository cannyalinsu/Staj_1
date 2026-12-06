import 'extra.dart';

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
    this.address = '',
    this.taxOffice = '',
    this.extra = const {},
  });

  /// Bu sürümün tanımadığı alanlar (bkz. [unknownFields]).
  final Map<String, Object?> extra;

  final String? id;
  final String name;
  final String taxId;
  final BookType bookType;

  /// İşletmeye kayıtlı binek otomobil var mı (%70 gider kuralı).
  final bool hasCar;
  final String? advisorUid;
  final List<String> memberUids;

  /// Fatura başlığı için.
  final String address;
  final String taxOffice;

  Company copyWith({String? id, String? name, String? taxId, BookType? bookType, bool? hasCar, String? address, String? taxOffice}) => Company(
    extra: extra,
    id: id ?? this.id,
    name: name ?? this.name,
    taxId: taxId ?? this.taxId,
    bookType: bookType ?? this.bookType,
    hasCar: hasCar ?? this.hasCar,
    advisorUid: advisorUid,
    memberUids: memberUids,
    address: address ?? this.address,
    taxOffice: taxOffice ?? this.taxOffice,
  );

  /// Firmanın sorumlusu: müşaviri ya da müşaviri yoksa tek üyesi. Firmayı yalnız o silebilir;
  /// hesabını silmeden önce firmayı silmesi (ya da devretmesi) gerekir, yoksa firma sahipsiz kalır.
  bool isResponsible(String? uid) =>
      uid != null && (advisorUid == null ? memberUids.length == 1 && memberUids.first == uid : advisorUid == uid);

  Map<String, Object?> toMap() => {
    ...extra,
    'name': name,
    'taxId': taxId,
    'bookType': bookType.name,
    'hasCar': hasCar,
    'advisorUid': advisorUid,
    'memberUids': memberUids,
    'address': address,
    'taxOffice': taxOffice,
  };

  factory Company.fromMap(String id, Map<String, Object?> m) => Company(
    extra: unknownFields(m, _keys),
    id: id,
    name: m['name'] as String? ?? '',
    taxId: m['taxId'] as String? ?? '',
    bookType: BookType.values.where((b) => b.name == m['bookType']).firstOrNull ?? BookType.balance,
    hasCar: m['hasCar'] == true,
    advisorUid: m['advisorUid'] as String?,
    memberUids: [for (final u in (m['memberUids'] as List? ?? const [])) u as String],
    address: m['address'] as String? ?? '',
    taxOffice: m['taxOffice'] as String? ?? '',
  );
}

const _keys = {'name', 'taxId', 'bookType', 'hasCar', 'advisorUid', 'memberUids', 'address', 'taxOffice'};
