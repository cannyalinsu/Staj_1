import 'package:material_ui/material_ui.dart';

/// Uygulamanın hareket değerleri. Animasyonlar az ve kısa: sadece ani
/// değişimleri yumuşatmak ve nadir anlara (ilk kullanım) yer açmak için.
abstract final class Motion {
  /// Hızlı başlayıp yumuşak duran eğri (ease-out).
  static const easeOut = Cubic(0.23, 1, 0.32, 1);

  /// Bölüm açılıp kapanması, bant/araç çubuğu.
  static const reveal = Duration(milliseconds: 220);

  /// İşaretlenen maddenin yerinden taşınmadan önce görünür kalma süresi.
  static const checkHold = Duration(milliseconds: 280);

  /// Nadir anlar (ilk kullanım ekranı).
  static const entrance = Duration(milliseconds: 300);

  /// Telefonda "animasyonları kaldır" açıksa süreyi sıfırlar.
  static Duration of(BuildContext context, Duration d) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : d;
}

/// [child] `null`'dan bir widget'a (veya tersine) geçerken yüksekliği ve
/// opaklığı yumuşakça değiştirir; içerik aşağı "zıplamaz".
class Reveal extends StatelessWidget {
  const Reveal({super.key, this.child});

  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final duration = Motion.of(context, Motion.reveal);
    return AnimatedSize(
      duration: duration,
      curve: Motion.easeOut,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: duration,
        switchInCurve: Motion.easeOut,
        switchOutCurve: Curves.easeIn,
        // Varsayılan ortalar; bölümler sola dayalı olmalı.
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.topLeft,
          children: [...previous, ?current],
        ),
        child: child ?? const SizedBox(width: double.infinity),
      ),
    );
  }
}
