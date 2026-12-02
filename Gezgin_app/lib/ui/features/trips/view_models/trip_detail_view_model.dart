import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../../../../data/repositories/note_repository.dart';
import '../../../../data/repositories/photo_repository.dart';
import '../../../../data/repositories/trip_repository.dart';
import '../../../../data/services/share_service.dart';
import '../../../../domain/gpx.dart';
import '../../../../domain/models/field_note.dart';
import '../../../../domain/models/photo.dart';
import '../../../../domain/models/track_point.dart';
import '../../../../domain/models/trip.dart';
import '../../../../domain/stats.dart';

class TripDetailViewModel extends ChangeNotifier {
  TripDetailViewModel(
    this._repo,
    this._photos,
    this._notes,
    this._share,
    this.tripId,
  );

  final TripRepository _repo;
  final PhotoRepository _photos;
  final NoteRepository _notes;
  final ShareService _share;
  List<TrackPoint> _points = const [];
  final int tripId;

  Trip? trip;
  List<LatLng> route = const [];

  /// Yükseklik profili; rakım verisi yoksa boş.
  List<ElevationPoint> profile = const [];

  /// Toplam tırmanış (m).
  double climbM = 0;
  List<Photo> photos = const [];
  List<FieldNote> notes = const [];
  bool loading = true;

  Future<void> load() async {
    trip = await _repo.byId(tripId);
    final points = _points = await _repo.points(tripId);
    route = points.map((p) => p.latLng).toList();
    profile = elevationProfile(points);
    climbM = elevationGain(points);
    photos = await _photos.ofTrip(tripId);
    notes = await _notes.ofTrip(tripId);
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

  /// Rotayı, notları ve fotoğraf iğnelerini GPX olarak paylaşır.
  Future<void> shareGpx() async {
    final t = trip;
    if (t == null) return;
    await _share.shareGpx(
      fileName: gpxFileName(t.title),
      content: buildGpx(t, _points, notes: notes, photos: photos),
      title: t.title,
    );
  }

  Future<void> deleteNote(FieldNote note) async {
    await _notes.delete(note.id);
    notes = notes.where((n) => n.id != note.id).toList();
    notifyListeners();
  }

  Future<void> delete() async {
    for (final p in photos) {
      await _photos.delete(p);
    }
    await _repo.delete(tripId);
  }
}
