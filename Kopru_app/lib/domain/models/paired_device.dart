import 'dart:convert';

/// Eşleşmiş karşı cihaz. Telefonda bilgisayarlar, bilgisayarda telefonlar.
class PairedDevice {
  const PairedDevice({
    required this.id,
    required this.name,
    required this.publicKey,
    required this.lastSeen,
    this.addresses = const [],
    this.port,
  });

  final String id;
  final String name;
  final List<int> publicKey;
  final DateTime lastSeen;

  /// Bilgisayarın son bilinen adresleri (yalnız telefonda dolu).
  final List<String> addresses;
  final int? port;

  PairedDevice copyWith({
    String? name,
    DateTime? lastSeen,
    List<String>? addresses,
    int? port,
  }) => PairedDevice(
    id: id,
    name: name ?? this.name,
    publicKey: publicKey,
    lastSeen: lastSeen ?? this.lastSeen,
    addresses: addresses ?? this.addresses,
    port: port ?? this.port,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'key': base64Encode(publicKey),
    'seen': lastSeen.millisecondsSinceEpoch,
    'addresses': addresses,
    'port': ?port,
  };

  factory PairedDevice.fromJson(Map<String, Object?> m) => PairedDevice(
    id: m['id'] as String,
    name: m['name'] as String,
    publicKey: base64Decode(m['key'] as String),
    lastSeen: DateTime.fromMillisecondsSinceEpoch((m['seen'] as num).toInt()),
    addresses: [for (final a in (m['addresses'] as List? ?? const [])) '$a'],
    port: (m['port'] as num?)?.toInt(),
  );
}
