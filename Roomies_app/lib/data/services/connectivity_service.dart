import 'package:connectivity_plus/connectivity_plus.dart';

abstract interface class ConnectivityService {
  /// Şu anki durumla başlar; telefonda hiç ağ yoksa `false`.
  Stream<bool> watchOnline();
}

class DeviceConnectivityService implements ConnectivityService {
  final _connectivity = Connectivity();

  static bool _online(List<ConnectivityResult> results) =>
      results.any((r) => r != ConnectivityResult.none);

  @override
  Stream<bool> watchOnline() async* {
    yield _online(await _connectivity.checkConnectivity());
    yield* _connectivity.onConnectivityChanged.map(_online);
  }
}
