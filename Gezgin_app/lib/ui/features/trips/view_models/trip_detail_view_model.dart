import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../../../../data/repositories/photo_repository.dart';
import '../../../../data/repositories/trip_repository.dart';
import '../../../../domain/models/photo.dart';
import '../../../../domain/models/trip.dart';

class TripDetailViewModel extends ChangeNotifier {
  TripDetailViewModel(this._repo, this._photos, this.tripId);

  final TripRepository _repo;
  final PhotoRepository _photos;
  final int tripId;

  Trip? trip;
  List<LatLng> route = const [];
  List<Photo> photos = const [];
  bool loading = true;

  Future<void> load() async {
    trip = await _repo.byId(tripId);
    route = (await _repo.points(tripId)).map((p) => p.latLng).toList();
    photos = await _photos.ofTrip(tripId);
    loading = false;
    notifyListeners();
  }

  Future<void> rename(String title) async {
    final t = title.trim();
    if (trip == null || t.isEmpty) return;
    trip = await _repo.finish(tripId, title: t, endedAt: trip!.endedAt);
    notifyListeners();
  }

  Future<void> reloadPhotos() async {
    photos = await _photos.ofTrip(tripId);
    notifyListeners();
  }

  Future<void> delete() async {
    for (final p in photos) {
      await _photos.delete(p);
    }
    await _repo.delete(tripId);
  }
}
