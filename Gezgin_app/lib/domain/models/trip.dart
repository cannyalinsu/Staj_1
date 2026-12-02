/// Kaydedilmiş (ya da kaydı süren) bir gezi.
class Trip {
  const Trip({
    required this.id,
    required this.title,
    required this.startedAt,
    this.endedAt,
    this.distanceM = 0,
    this.steps,
  });

  final int id;
  final String title;
  final DateTime startedAt;
  final DateTime? endedAt;
  final double distanceM;

  /// Kayıt boyunca atılan adım; sensör/izin yoksa null.
  final int? steps;

  bool get isFinished => endedAt != null;

  Duration get duration => (endedAt ?? DateTime.now()).difference(startedAt);

  /// Ortalama hız (km/sa); süre çok kısaysa 0.
  double get avgSpeedKmh {
    final s = duration.inSeconds;
    return s < 10 ? 0 : distanceM / s * 3.6;
  }

  factory Trip.fromRow(Map<String, Object?> r) => Trip(
    id: r['id'] as int,
    title: r['title'] as String,
    startedAt: DateTime.fromMillisecondsSinceEpoch(r['started_at'] as int),
    endedAt: r['ended_at'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(r['ended_at'] as int),
    distanceM: (r['distance_m'] as num).toDouble(),
    steps: r['steps'] as int?,
  );
}
