import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/protocol/keys.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/surfaces.dart';
import '../touchpad_gestures.dart';
import '../view_models/control_view_model.dart';

/// Tam ekran touchpad + altta basılı tutulabilen sol/sağ tuşlar.
class TouchpadPage extends ConsumerStatefulWidget {
  const TouchpadPage({super.key});

  @override
  ConsumerState<TouchpadPage> createState() => _TouchpadPageState();
}

class _TouchpadPageState extends ConsumerState<TouchpadPage> {
  late final ControlViewModel _vm = ref.read(controlViewModelProvider.notifier);
  late final _gestures = TouchpadGestures(
    onMove: _vm.move,
    onScroll: _vm.scroll,
    onClick: _vm.click,
    onButton: _vm.button,
  );

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    final speed = ref.watch(controlViewModelProvider.select((s) => s.speed));
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 104),
      child: Column(
        children: [
          Row(
            children: [
              const SectionLabel('Touchpad'),
              const Spacer(),
              _SpeedChip(speed: speed, onTap: () => _showSettings(context)),
            ],
          ),
          const SizedBox(height: 14),
          Expanded(
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) => setState(
                () => _gestures.down(e.pointer, e.localPosition, e.timeStamp),
              ),
              onPointerMove: (e) =>
                  setState(() => _gestures.move(e.pointer, e.localPosition)),
              onPointerUp: (e) =>
                  setState(() => _gestures.up(e.pointer, e.timeStamp)),
              onPointerCancel: (e) =>
                  setState(() => _gestures.cancel(e.pointer)),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(30),
                child: CustomPaint(
                  painter: _PadPainter(
                    fingers: _gestures.fingers.toList(),
                    p: p,
                  ),
                  child: _gestures.fingers.isEmpty
                      ? Center(
                          child: Text(
                            'Kaydır  ·  dokun  ·  iki parmakla kaydır',
                            style: TextStyle(color: p.faint, fontSize: 15),
                          ),
                        )
                      : const SizedBox.expand(),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 64,
            child: Row(
              children: [
                Expanded(
                  child: _HoldButton(
                    label: 'Sol',
                    onDown: () => _vm.button(MouseButton.left, true),
                    onUp: () => _vm.button(MouseButton.left, false),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _HoldButton(
                    label: 'Sağ',
                    onDown: () => _vm.button(MouseButton.right, true),
                    onUp: () => _vm.button(MouseButton.right, false),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showSettings(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    builder: (_) => const _TouchpadSettings(),
  );
}

class _SpeedChip extends StatelessWidget {
  const _SpeedChip({required this.speed, required this.onTap});
  final double speed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    return Material(
      color: p.panelHigh,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.tune_rounded, size: 17, color: p.muted),
              const SizedBox(width: 8),
              Text(
                '${speed.toStringAsFixed(1)}×',
                style: AppTheme.number(p, 17),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Basınca tuşu indirir, bırakınca kaldırır: diğer parmakla touchpad'de
/// sürükleme yapılabilir.
class _HoldButton extends StatefulWidget {
  const _HoldButton({
    required this.label,
    required this.onDown,
    required this.onUp,
  });

  final String label;
  final VoidCallback onDown;
  final VoidCallback onUp;

  @override
  State<_HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<_HoldButton> {
  var _down = false;

  void _set(bool down) {
    if (_down == down) return;
    setState(() => _down = down);
    down ? widget.onDown() : widget.onUp();
  }

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 90),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          color: _down ? p.track : p.panelHigh,
          border: Border.all(color: _down ? p.steel : p.stroke),
        ),
        child: SectionLabel(widget.label, size: 13),
      ),
    );
  }
}

class _PadPainter extends CustomPainter {
  _PadPainter({required this.fingers, required this.p});

  final List<Offset> fingers;
  final KopruPalette p;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [p.panelHigh, p.panel],
        ).createShader(rect),
    );
    // Hafif nokta ızgarası: yüzeyin dokunulabilir olduğunu söyler.
    final dot = Paint()..color = p.text.withValues(alpha: 0.05);
    const gap = 28.0;
    for (var y = gap / 2; y < size.height; y += gap) {
      for (var x = gap / 2; x < size.width; x += gap) {
        canvas.drawCircle(Offset(x, y), 1.3, dot);
      }
    }
    for (final f in fingers) {
      canvas.drawCircle(
        f,
        56,
        Paint()
          ..shader = RadialGradient(
            colors: [
              p.indigo.withValues(alpha: 0.45),
              p.indigo.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: f, radius: 56)),
      );
      canvas.drawCircle(f, 9, Paint()..color = p.text.withValues(alpha: 0.85));
    }
  }

  @override
  bool shouldRepaint(_PadPainter old) => true;
}

class _TouchpadSettings extends ConsumerWidget {
  const _TouchpadSettings();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = KopruPalette.of(context);
    final s = ref.watch(controlViewModelProvider);
    final vm = ref.read(controlViewModelProvider.notifier);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SectionLabel('İmleç hızı'),
              const Spacer(),
              Text(
                '${s.speed.toStringAsFixed(1)}×',
                style: AppTheme.number(p, 22),
              ),
            ],
          ),
          Slider(
            value: s.speed,
            min: 1,
            max: 3,
            divisions: 20,
            activeColor: p.steel,
            inactiveColor: p.track,
            onChanged: vm.setSpeed,
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: s.naturalScroll,
            onChanged: (_) => vm.toggleNaturalScroll(),
            activeThumbColor: p.text,
            activeTrackColor: p.steel,
            title: const Text('Doğal kaydırma', style: TextStyle(fontSize: 17)),
            subtitle: Text(
              'Parmak yukarı gidince sayfa aşağı iner.',
              style: TextStyle(color: p.muted),
            ),
          ),
        ],
      ),
    );
  }
}
