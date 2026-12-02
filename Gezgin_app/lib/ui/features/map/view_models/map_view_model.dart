import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../../../../data/services/location_service.dart';

enum MapStatus { loading, ready, denied, deniedForever, serviceOff, error }

class MapViewModel extends ChangeNotifier {
  MapViewModel(this._location);

  final LocationService _location;
  StreamSubscription? _sub;

  MapStatus status = MapStatus.loading;
  LatLng? position;
  double? accuracy;
  bool follow = true;

  Future<void> start() async {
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
        try {
          final p = await _location.current();
          position = LatLng(p.latitude, p.longitude);
          accuracy = p.accuracy;
          status = MapStatus.ready;
          await _sub?.cancel();
          _sub = _location.stream().listen((p) {
            position = LatLng(p.latitude, p.longitude);
            accuracy = p.accuracy;
            notifyListeners();
          });
        } catch (_) {
          status = MapStatus.error;
        }
    }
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
