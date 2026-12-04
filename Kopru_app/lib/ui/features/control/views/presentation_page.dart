import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/services/volume_keys.dart';
import '../../../core/format.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/ring_gauge.dart';
import '../../../core/widgets/surfaces.dart';
import '../view_models/control_view_model.dart';

/// Sunum kumandası: süre halkası, büyük önceki/sonraki alanları, ses
/// tuşlarıyla slayt değiştirme.
class PresentationPage extends ConsumerStatefulWidget {
  const PresentationPage({super.key, required this.header});

  /// Kumanda sekmesinin bölüm seçicisi.
  final Widget header;

  @override
  ConsumerState<PresentationPage> createState() => _PresentationPageState();
}

class _PresentationPageState extends ConsumerState<PresentationPage> {
  late final Object _keys;

  @override
  void initState() {
    super.initState();
    // Telefonun ses tuşları: yukarı sonraki, aşağı önceki slayt.
    final vm = ref.read(controlViewModelProvider.notifier);
    _keys = VolumeKeys.listen((up) => up ? vm.nextSlide() : vm.previousSlide());
  }

  @override
  void dispose() {
    VolumeKeys.stop(_keys);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    final s = ref.watch(controlViewModelProvider);
    final vm = ref.read(controlViewModelProvider.notifier);
    final presenting = s.presentingSince != null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 104),
      child: Column(
        children: [
          Align(alignment: Alignment.centerLeft, child: widget.header),
          const SizedBox(height: 14),
          Row(
            children: [
              SectionLabel('Süre', size: 12, color: p.muted),
              const Spacer(),
              for (final m in const [5, 10, 15, 20])
                _MinuteChip(
                  minutes: m,
                  selected: s.targetMinutes == m,
                  onTap: () => vm.setTarget(m),
                ),
            ],
          ),
          const Spacer(),
          StreamBuilder(
            stream: Stream.periodic(const Duration(seconds: 1)),
            builder: (context, _) {
              final elapsed = presenting
                  ? DateTime.now().difference(s.presentingSince!)
                  : Duration.zero;
              final ratio = elapsed.inSeconds / (s.targetMinutes * 60);
              return RingGauge(
                size: 196,
                value: ratio,
                display: clock(elapsed),
                label: presenting
                    ? (ratio >= 1 ? 'Süre doldu' : 'Slayt ${s.slide}')
                    : 'Hazır',
                // Son %15'te uyarı rengine döner.
                color: ratio >= 0.85 ? p.danger : p.electric,
              );
            },
          ),
          const Spacer(),
          SizedBox(
            height: 210,
            child: Row(
              children: [
                Expanded(
                  flex: 2,
                  child: _SlideButton(
                    icon: Icons.chevron_left_rounded,
                    label: 'Önceki',
                    onTap: vm.previousSlide,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 3,
                  child: _SlideButton(
                    icon: Icons.chevron_right_rounded,
                    label: 'Sonraki',
                    onTap: vm.nextSlide,
                    tint: p.indigo,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: PillButton(
                  label: presenting ? 'Bitir' : 'Başlat',
                  solid: !presenting,
                  onPressed: presenting
                      ? vm.endPresentation
                      : vm.startPresentation,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: PillButton(label: 'Karart', onPressed: vm.blackScreen),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Ses tuşlarıyla da slayt değiştirebilirsin.',
            style: TextStyle(color: p.muted, fontSize: 14),
          ),
        ],
      ),
    );
  }
}

class _MinuteChip extends StatelessWidget {
  const _MinuteChip({
    required this.minutes,
    required this.selected,
    required this.onTap,
  });

  final int minutes;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Material(
        color: selected ? p.text : p.panelHigh,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Text(
              '$minutes',
              style: AppTheme.number(
                p,
                17,
                color: selected ? p.bgBottom : p.muted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SlideButton extends StatelessWidget {
  const _SlideButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.tint,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    return Panel(
      tint: tint,
      onTap: onTap,
      padding: EdgeInsets.zero,
      child: SizedBox.expand(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 64, color: p.text),
            const SizedBox(height: 6),
            SectionLabel(label, size: 13),
          ],
        ),
      ),
    );
  }
}
