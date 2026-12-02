import 'dart:ui';

import '../geometry.dart';

/// ARCore'dan gelen bir kamera karesinin özeti (ArMeasureView.kt).
///
/// Dünya konumları zemin düzleminde metre: x sağ, y = ARCore z (kullanıcıya
/// doğru). Ekran konumları mantıksal piksel; köşe kameranın arkasındaysa null.
class ArFrame {
  const ArFrame({
    required this.tracking,
    this.failureReason,
    this.planeFound = false,
    this.aim,
    this.corners = const [],
    this.cornersOnScreen = const [],
    this.planes = const [],
  });

  final bool tracking;
  final String? failureReason;
  final bool planeFound;

  /// Ekran ortasındaki nişangâhın zemindeki noktası; zemine bakmıyorsa null.
  final Vec2? aim;
  final List<Vec2> corners;
  final List<Offset?> cornersOnScreen;
  final List<List<Offset>> planes;

  factory ArFrame.fromMap(Map<Object?, Object?> m, double pixelRatio) {
    if (m['state'] != 'tracking') {
      return ArFrame(tracking: false, failureReason: m['reason'] as String?);
    }
    List<double> nums(Object? v) => [
      for (final n in (v as List? ?? const [])) (n as num).toDouble(),
    ];

    final world = nums(m['world']);
    final screen = nums(m['screen']);
    final aim = nums(m['aim']);
    return ArFrame(
      tracking: true,
      planeFound: m['planeFound'] == true,
      aim: aim.length == 2 ? Vec2(aim[0], aim[1]) : null,
      corners: [
        for (var i = 0; i + 1 < world.length; i += 2)
          Vec2(world[i], world[i + 1]),
      ],
      cornersOnScreen: [
        for (var i = 0; i + 1 < screen.length; i += 2)
          screen[i].isNaN
              ? null
              : Offset(screen[i] / pixelRatio, screen[i + 1] / pixelRatio),
      ],
      planes: [
        for (final p in (m['planes'] as List? ?? const []))
          [
            for (var i = 0, l = nums(p); i + 1 < l.length; i += 2)
              Offset(l[i] / pixelRatio, l[i + 1] / pixelRatio),
          ],
      ],
    );
  }
}
