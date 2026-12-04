enum TransferStatus { waiting, running, done, failed, canceled }

/// Bir dosya aktarımının anlık durumu.
class Transfer {
  const Transfer({
    required this.id,
    required this.name,
    required this.size,
    required this.outgoing,
    this.bytes = 0,
    this.status = TransferStatus.waiting,
    this.startedAt,
    this.endedAt,
    this.location,
    this.error,
  });

  final int id;
  final String name;
  final int size;

  /// Bu cihazdan karşıya gidiyorsa true.
  final bool outgoing;

  /// Karşının onayladığı (gönderirken) ya da diske yazılan (alırken) bayt.
  final int bytes;
  final TransferStatus status;
  final DateTime? startedAt;
  final DateTime? endedAt;

  /// Kaydedilen dosyanın yolu ya da Android içerik adresi.
  final String? location;
  final String? error;

  /// İki yönün kimlikleri çakışmasın diye.
  String get key => '${outgoing ? 'o' : 'i'}$id';

  double get progress => size == 0 ? 1 : (bytes / size).clamp(0, 1);

  bool get active =>
      status == TransferStatus.waiting || status == TransferStatus.running;

  /// Saniyede bayt; sürmüyorsa ya da daha başlamadıysa null.
  double? speed([DateTime? now]) {
    final start = startedAt;
    if (start == null) return null;
    final ms = (endedAt ?? now ?? DateTime.now()).difference(start);
    if (ms.inMilliseconds < 300) return null;
    return bytes / (ms.inMicroseconds / 1e6);
  }

  Transfer copyWith({
    int? bytes,
    TransferStatus? status,
    DateTime? startedAt,
    DateTime? endedAt,
    String? location,
    String? error,
  }) => Transfer(
    id: id,
    name: name,
    size: size,
    outgoing: outgoing,
    bytes: bytes ?? this.bytes,
    status: status ?? this.status,
    startedAt: startedAt ?? this.startedAt,
    endedAt: endedAt ?? this.endedAt,
    location: location ?? this.location,
    error: error ?? this.error,
  );
}
