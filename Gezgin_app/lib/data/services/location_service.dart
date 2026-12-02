import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart' as ph;

enum LocationStatus { granted, denied, deniedForever, serviceOff }

/// GPS erişimi: izin, servis durumu, anlık ve canlı konum.
class LocationService {
  Future<LocationStatus> ensureAccess() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return LocationStatus.serviceOff;
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    return switch (permission) {
      LocationPermission.denied => LocationStatus.denied,
      LocationPermission.deniedForever => LocationStatus.deniedForever,
      _ => LocationStatus.granted,
    };
  }

  /// Taze konum; GPS sinyali gelmezse [TimeoutException] fırlatır.
  Future<Position> current() => Geolocator.getCurrentPosition(
    locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.high,
      timeLimit: Duration(seconds: 20),
    ),
  );

  /// Cihazın bildiği son konum (anında döner, olmayabilir).
  Future<Position?> lastKnown() => Geolocator.getLastKnownPosition();

  /// Canlı konum. [recording] açıkken Android ön plan servisi başlar:
  /// ekran kapansa ya da uygulama arka plana geçse de konum gelmeye devam
  /// eder (bildirimde "Gezi kaydediliyor" görünür).
  Stream<Position> stream({bool recording = false}) =>
      Geolocator.getPositionStream(
        locationSettings: AndroidSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: recording ? 3 : 5,
          intervalDuration: const Duration(seconds: 2),
          foregroundNotificationConfig: recording
              ? const ForegroundNotificationConfig(
                  notificationTitle: 'Gezi kaydediliyor',
                  notificationText: 'Rotan arka planda çiziliyor.',
                  notificationChannelName: 'Gezi kaydı',
                  enableWakeLock: true,
                  setOngoing: true,
                  notificationIcon: AndroidResource(
                    name: 'ic_launcher_monochrome',
                    defType: 'drawable',
                  ),
                )
              : null,
        ),
      );

  /// Android 13+ kayıt bildirimini gösterebilmek için izin ister.
  /// Verilmese de kayıt çalışır; yalnızca bildirim görünmez.
  Future<void> requestNotifications() => ph.Permission.notification.request();

  Future<void> openAppSettings() => Geolocator.openAppSettings();
  Future<void> openLocationSettings() => Geolocator.openLocationSettings();
}
