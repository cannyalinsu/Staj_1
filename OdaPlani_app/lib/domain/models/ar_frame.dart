import 'dart:ui';

import '../geometry.dart';
import '../scan_tracker.dart';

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
    this.floorY,
    this.viewProj = const [],
    this.viewport = Size.zero,
    this.pixelRatio = 1,
    this.detections = const [],
  });

  final bool tracking;
  final String? failureReason;
  final bool planeFound;

  /// Ekran ortasındaki nişangâhın zemindeki noktası; zemine bakmıyorsa null.
  final Vec2? aim;
  final List<Vec2> corners;
  final List<Offset?> cornersOnScreen;
  final List<List<Offset>> planes;

  /// Zemin düzleminin ARCore dünyasındaki yüksekliği.
  final double? floorY;

  /// OpenGL görünüm×izdüşüm matrisi (sütun sıralı) ve görünüm boyutu (px).
  final List<double> viewProj;
  final Size viewport;
  final double pixelRatio;

  /// Bu karede biten eşya taramasının sonuçları (çoğu karede boş).
  final List<Sighting> detections;

  /// ARCore dünya noktasını ekrana (mantıksal piksel) izdüşürür; kameranın
  /// arkasındaysa null.
  Offset? project(double x, double y, double z) {
    final m = viewProj;
    if (m.length != 16 || viewport.isEmpty) return null;
    final cx = m[0] * x + m[4] * y + m[8] * z + m[12];
    final cy = m[1] * x + m[5] * y + m[9] * z + m[13];
    final cw = m[3] * x + m[7] * y + m[11] * z + m[15];
    if (cw <= 1e-6) return null;
    return Offset(
      (cx / cw + 1) / 2 * viewport.width / pixelRatio,
      (1 - cy / cw) / 2 * viewport.height / pixelRatio,
    );
  }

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
    final viewport = nums(m['viewport']);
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
      floorY: (m['floorY'] as num?)?.toDouble(),
      viewProj: nums(m['viewProj']),
      viewport: viewport.length == 2
          ? Size(viewport[0], viewport[1])
          : Size.zero,
      pixelRatio: pixelRatio,
      detections: [
        for (final d in (m['detections'] as List? ?? const []))
          ?Sighting.fromMap(d as Map<Object?, Object?>),
      ],
    );
  }
}
