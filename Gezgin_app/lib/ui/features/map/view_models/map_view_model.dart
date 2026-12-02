import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../../../data/repositories/photo_repository.dart';
import '../../../../data/repositories/trip_repository.dart';
import '../../../../data/services/location_service.dart';
import '../../../../domain/models/photo.dart';
import '../../../../domain/models/track_point.dart';
import '../../../../domain/models/trip.dart';
import '../../../../domain/track_filter.dart';

enum MapStatus { loading, ready, denied, deniedForever, serviceOff, error }

class MapViewModel extends ChangeNotifier {
  MapViewModel(this._location, this._trips, this._photos);

  final LocationService _location;
  final TripRepository _trips;
  final PhotoRepository _photos;

  /// Haritadaki tüm fotoğraf iğneleri.
  List<Photo> photos = const [];

  /// Fotoğraf kopyalanıp etiketlenirken true.
  bool addingPhoto = false;

  Future<void> loadPhotos() async {
    photos = await _photos.all();
    notifyListeners();
  }

  /// Fotoğraf seçtirir, etiketler ve iğneler. Kayıt sürüyorsa geziye bağlar.
  Future<Photo?> addPhoto({required bool camera}) async {
    if (addingPhoto || position == null) return null;
    final source = await _photos.pick(camera: camera);
    if (source == null) return null;
    addingPhoto = true;
    notifyListeners();
    try {
      final photo = await _photos.add(
        source,
        tripId: _active?.id,
        fallback: position!,
      );
      photos = [...photos, photo];
      return photo;
    } finally {
      addingPhoto = false;
      notifyListeners();
    }
  }

  StreamSubscription<Position>? _sub;

  MapStatus status = MapStatus.loading;
  LatLng? position;
  double? accuracy;
  bool follow = true;
  Position? _lastFix;

  // Kayıt durumu
  Trip? _active;
  TrackFilter _filter = TrackFilter();
  final List<LatLng> track = [];
  bool busy = false;

  bool get isRecording => _active != null;
  DateTime? get recordingStartedAt => _active?.startedAt;
  double get distanceM => _filter.totalM;
  String? get activeTitle => _active?.title;

  Future<void> start() async {
    unawaited(loadPhotos());
    status = MapStatus.loading;
    notifyListeners();
    final access = await _location.ensureAccess();
    switch (access) {
      case LocationStatus.serviceOff:
        status = MapStatus.serviceOff;
      case LocationStatus.denied:
        status = MapStatus.denied;
      case LocationStatus.deniedForever:
        status = MapStatus.deniedForever;
      case LocationStatus.granted:
        // Akışı hemen başlat; ilk konum hangisinden gelirse harita açılır.
        await _listen();
        final last = await _location.lastKnown();
        if (last != null && position == null) {
          _onPosition(last, notify: false);
        }
        if (position == null) {
          try {
            _onPosition(await _location.current(), notify: false);
          } catch (_) {}
        }
        status = position == null ? MapStatus.error : MapStatus.ready;
    }
    notifyListeners();
  }

  Future<void> _listen() async {
    await _sub?.cancel();
    _sub = _location.stream(recording: isRecording).listen(_onPosition);
  }

  void _onPosition(Position p, {bool notify = true}) {
    _lastFix = p;
    position = LatLng(p.latitude, p.longitude);
    accuracy = p.accuracy;
    if (status == MapStatus.loading || status == MapStatus.error) {
      status = MapStatus.ready;
    }
    if (isRecording) _record(p);
    if (notify) notifyListeners();
  }

  void _record(Position p) {
    final point = TrackPoint(
      lat: p.latitude,
      lng: p.longitude,
      time: p.timestamp,
      altitude: p.altitude,
      accuracy: p.accuracy,
    );
    if (_filter.accept(point) == null) return;
    track.add(point.latLng);
    _trips.addPoint(_active!.id, point, _filter.totalM);
  }

  Future<void> startRecording() async {
    if (isRecording || busy) return;
    busy = true;
    notifyListeners();
    await _location.requestNotifications();
    _active = await _trips.start(DateTime.now());
    _filter = TrackFilter();
    track.clear();
    follow = true;
    if (_lastFix != null) _record(_lastFix!);
    await _listen();
    busy = false;
    notifyListeners();
  }

  /// Rota kaydedilecek kadar uzun mu? (en az iki nokta)
  bool get canSave => track.length >= 2;

  /// Kaydı bitirir; rota çok kısaysa siler ve null döner.
  Future<Trip?> finishRecording(String title) async {
    final trip = _active;
    if (trip == null) return null;
    final saved = canSave
        ? await _trips.finish(
            trip.id,
            title: title.trim().isEmpty ? trip.title : title.trim(),
          )
        : null;
    if (saved == null) {
      await _photos.detach(trip.id);
      await _trips.delete(trip.id);
    }
    await _reset();
    return saved;
  }

  Future<void> discardRecording() async {
    final trip = _active;
    if (trip == null) return;
    await _photos.detach(trip.id);
    await _trips.delete(trip.id);
    await _reset();
  }

  Future<void> _reset() async {
    _active = null;
    track.clear();
    _filter = TrackFilter();
    await _listen();
    notifyListeners();
  }

  void setFollow(bool value) {
    if (follow == value) return;
    follow = value;
    notifyListeners();
  }

  Future<void> openSettings() => status == MapStatus.serviceOff
      ? _location.openLocationSettings()
      : _location.openAppSettings();

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
