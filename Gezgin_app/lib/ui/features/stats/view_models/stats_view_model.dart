import 'package:flutter/foundation.dart';

import '../../../../data/repositories/note_repository.dart';
import '../../../../data/repositories/photo_repository.dart';
import '../../../../data/repositories/trip_repository.dart';
import '../../../../domain/models/trip.dart';
import '../../../../domain/stats.dart';

enum StatsPeriod { week, month }

class StatsViewModel extends ChangeNotifier {
  StatsViewModel(this._trips, this._photos, this._notes, {DateTime? now})
    : _now = now ?? DateTime.now();

  final TripRepository _trips;
  final PhotoRepository _photos;
  final NoteRepository _notes;
  final DateTime _now;

  bool loading = true;
  List<Trip> trips = const [];
  int photoCount = 0;
  int noteCount = 0;
  StatsPeriod period = StatsPeriod.week;

  Future<void> load() async {
    trips = await _trips.trips();
    photoCount = (await _photos.all()).length;
    noteCount = (await _notes.all()).length;
    loading = false;
    notifyListeners();
  }

  void setPeriod(StatsPeriod p) {
    if (period == p) return;
    period = p;
    notifyListeners();
  }

  List<Bucket> get buckets => period == StatsPeriod.week
      ? weeklyBuckets(trips, _now)
      : monthlyBuckets(trips, _now);

  double get totalDistanceM => trips.fold(0, (s, t) => s + t.distanceM);

  Duration get totalDuration =>
      trips.fold(Duration.zero, (s, t) => s + t.duration);

  Trip? get longest => trips.isEmpty
      ? null
      : trips.reduce((a, b) => a.distanceM >= b.distanceM ? a : b);

  /// Adım verisi olan gezilerin toplamı; hiç yoksa null.
  int? get totalSteps {
    final withSteps = trips.where((t) => t.steps != null);
    if (withSteps.isEmpty) return null;
    return withSteps.fold<int>(0, (s, t) => s + t.steps!);
  }
}
