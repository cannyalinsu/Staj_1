import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/services/volume_keys.dart';
import '../../../../domain/protocol/keys.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/surfaces.dart';
import '../view_models/control_view_model.dart';

/// Bilgisayarın medya kumandası: oynat/duraklat, parça, ses. Bu sayfa
/// açıkken telefonun ses tuşları bilgisayarın sesini değiştirir.
class MediaPage extends ConsumerStatefulWidget {
  const MediaPage({super.key, required this.header});

  final Widget header;

  @override
  ConsumerState<MediaPage> createState() => _MediaPageState();
}

class _MediaPageState extends ConsumerState<MediaPage> {
  late final ControlViewModel _vm = ref.read(controlViewModelProvider.notifier);
  late final Object _keys;

  @override
  void initState() {
    super.initState();
    _keys = VolumeKeys.listen(
      (up) => _vm.press(up ? Keys.volumeUp : Keys.volumeDown),
    );
  }

  @override
  void dispose() {
    VolumeKeys.stop(_keys);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 104),
      child: Column(
        children: [
          Align(alignment: Alignment.centerLeft, child: widget.header),
          const Spacer(),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _RoundKey(
                icon: Icons.skip_previous_rounded,
                tooltip: 'Önceki parça',
                onTap: () => _vm.press(Keys.prevTrack),
              ),
              _PlayButton(onTap: () => _vm.press(Keys.playPause)),
              _RoundKey(
                icon: Icons.skip_next_rounded,
                tooltip: 'Sonraki parça',
                onTap: () => _vm.press(Keys.nextTrack),
              ),
            ],
          ),
          const SizedBox(height: 18),
          SectionLabel('Oynat · Duraklat', size: 12, color: p.muted),
          const Spacer(),
          Panel(
            padding: const EdgeInsets.fromLTRB(22, 18, 18, 18),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionLabel('Bilgisayar sesi', size: 13),
                      const SizedBox(height: 4),
                      Text(
                        'Ses tuşları da çalışır.',
                        style: TextStyle(color: p.muted, fontSize: 14),
                      ),
                    ],
                  ),
                ),
                _RoundKey(
                  icon: Icons.volume_off_rounded,
                  tooltip: 'Sessiz',
                  size: 52,
                  onTap: () => _vm.press(Keys.mute),
                ),
                const SizedBox(width: 10),
                _RoundKey(
                  icon: Icons.remove_rounded,
                  tooltip: 'Sesi kıs',
                  size: 52,
                  onTap: () => _vm.press(Keys.volumeDown),
                ),
                const SizedBox(width: 10),
                _RoundKey(
                  icon: Icons.add_rounded,
                  tooltip: 'Sesi aç',
                  size: 52,
                  onTap: () => _vm.press(Keys.volumeUp),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Bilgisayarda çalan her şeyi yönetir: müzik, video, tarayıcı.',
            textAlign: TextAlign.center,
            style: TextStyle(color: p.muted, fontSize: 14),
          ),
        ],
      ),
    );
  }
}

/// Ortadaki büyük, indigo halkalı oynat/duraklat düğmesi.
class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    return Semantics(
      button: true,
      label: 'Oynat ya da duraklat',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 168,
          height: 168,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: p.panelHigh,
            border: Border.all(color: p.stroke),
            boxShadow: [
              BoxShadow(
                color: p.indigo.withValues(alpha: 0.35),
                blurRadius: 34,
              ),
            ],
          ),
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: p.indigo, width: 3),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.play_arrow_rounded, size: 52, color: p.text),
                Icon(Icons.pause_rounded, size: 44, color: p.text),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RoundKey extends StatelessWidget {
  const _RoundKey({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.size = 72,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: p.panelHigh,
        shape: CircleBorder(side: BorderSide(color: p.stroke)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox.square(
            dimension: size,
            child: Icon(icon, color: p.text, size: size * 0.46),
          ),
        ),
      ),
    );
  }
}
