import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../../../../data/repositories/trip_repository.dart';
import '../../../../domain/models/trip.dart';

class TripDetailViewModel extends ChangeNotifier {
  TripDetailViewModel(this._repo, this.tripId);

  final TripRepository _repo;
  final int tripId;

  Trip? trip;
  List<LatLng> route = const [];
  bool loading = true;

  Future<void> load() async {
    trip = await _repo.byId(tripId);
    route = (await _repo.points(tripId)).map((p) => p.latLng).toList();
    loading = false;
    notifyListeners();
  }

  Future<void> rename(String title) async {
    final t = title.trim();
    if (trip == null || t.isEmpty) return;
    trip = await _repo.finish(tripId, title: t, endedAt: trip!.endedAt);
    notifyListeners();
  }

  Future<void> delete() => _repo.delete(tripId);
}
