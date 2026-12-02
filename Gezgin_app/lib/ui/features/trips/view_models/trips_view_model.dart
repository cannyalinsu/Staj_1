import 'package:flutter/foundation.dart';

import '../../../../data/repositories/trip_repository.dart';
import '../../../../domain/models/trip.dart';

class TripsViewModel extends ChangeNotifier {
  TripsViewModel(this._repo);

  final TripRepository _repo;

  List<Trip> trips = const [];
  bool loading = true;

  double get totalDistanceM => trips.fold(0, (s, t) => s + t.distanceM);

  Future<void> load() async {
    trips = await _repo.trips();
    loading = false;
    notifyListeners();
  }
}
