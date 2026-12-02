import 'dart:async';

import 'package:pedometer/pedometer.dart';
import 'package:permission_handler/permission_handler.dart' as ph;
import 'package:sensors_plus/sensors_plus.dart';

import '../../domain/heading.dart';

/// Telefon sensörleri: adım sayacı ve pusula.
class SensorService {
  /// Adım izni (Android 10+ "Fiziksel etkinlik"). Verilmezse false.
  Future<bool> requestSteps() async =>
      (await ph.Permission.activityRecognition.request()).isGranted;

  /// Telefonun açılışından beri atılan toplam adım. Sensör yoksa hata verir.
  Stream<int> totalSteps() => Pedometer.stepCountStream.map((e) => e.steps);

  /// Yumuşatılmış pusula yönü (derece, 0 = kuzey).
  Stream<double> heading() {
    late StreamController<double> out;
    StreamSubscription? accSub, magSub;
    List<double>? acc;
    double? smooth;
    out = StreamController<double>(
      onListen: () {
        accSub = accelerometerEventStream(
          samplingPeriod: SensorInterval.uiInterval,
        ).listen((e) => acc = [e.x, e.y, e.z], onError: (_) {});
        magSub =
            magnetometerEventStream(samplingPeriod: SensorInterval.uiInterval)
                .listen((m) {
                  final a = acc;
                  if (a == null) return;
                  final h = headingFrom(
                    ax: a[0],
                    ay: a[1],
                    az: a[2],
                    mx: m.x,
                    my: m.y,
                    mz: m.z,
                  );
                  if (h == null) return;
                  smooth = smooth == null ? h : smoothAngle(smooth!, h);
                  out.add(smooth!);
                }, onError: (_) {});
      },
      onCancel: () async {
        await accSub?.cancel();
        await magSub?.cancel();
      },
    );
    return out.stream;
  }
}
