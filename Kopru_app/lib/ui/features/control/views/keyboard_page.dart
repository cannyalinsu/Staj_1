import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/protocol/keys.dart';
import '../../../../domain/text_delta.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/surfaces.dart';
import '../view_models/control_view_model.dart';

/// Canlı yazma alanı, yapışkan değiştiriciler, özel tuşlar ve kısayollar.
class KeyboardPage extends ConsumerStatefulWidget {
  const KeyboardPage({super.key});

  @override
  ConsumerState<KeyboardPage> createState() => _KeyboardPageState();
}

class _KeyboardPageState extends ConsumerState<KeyboardPage> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  var _sent = '';

  late final ControlViewModel _vm = ref.read(controlViewModelProvider.notifier);

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Alan her değiştiğinde farkı tuş vuruşu olarak yollar.
  void _onChanged(String now) {
    final delta = TextDelta.between(_sent, now);
    _sent = now;
    if (delta.isEmpty) return;
    // Yapışkan Ctrl/Alt varken tek harf kısayol olur; harf alanda kalmasın.
    final shortcut =
        ref.read(controlViewModelProvider).mods.isNotEmpty &&
        delta.deletions == 0 &&
        delta.insert.length == 1;
    _vm.backspace(delta.deletions);
    _vm.type(delta.insert);
    if (shortcut) _clear();
  }

  void _onSubmit(String _) {
    _vm.press(Keys.enter);
    _clear();
    _focus.requestFocus();
  }

  void _clear() {
    _text.clear();
    _sent = '';
  }

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    final mods = ref.watch(controlViewModelProvider.select((s) => s.mods));
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 120),
      children: [
        const SectionLabel('Klavye'),
        const SizedBox(height: 16),
        _TypeField(
          controller: _text,
          focus: _focus,
          onChanged: _onChanged,
          onSubmitted: _onSubmit,
        ),
        const SizedBox(height: 10),
        Text(
          'Yazdığın anında bilgisayara gider. Gönder tuşu Enter basar.',
          style: TextStyle(color: p.muted, fontSize: 14),
        ),
        const SizedBox(height: 26),
        SectionLabel('Basılı tut', size: 12, color: p.muted),
        const SizedBox(height: 12),
        Row(
          children: [
            for (final m in Modifier.values) ...[
              Expanded(
                child: _ModToggle(
                  // İngilizce tuş adı: Türkçe büyük harfe çevrilmesin.
                  label: m.name.toUpperCase(),
                  on: mods.contains(m),
                  onTap: () => _vm.toggleMod(m),
                ),
              ),
              if (m != Modifier.values.last) const SizedBox(width: 10),
            ],
          ],
        ),
        const SizedBox(height: 26),
        SectionLabel('Tuşlar', size: 12, color: p.muted),
        const SizedBox(height: 12),
        _KeyGrid(onKey: _vm.press),
        const SizedBox(height: 26),
        SectionLabel('Kısayollar', size: 12, color: p.muted),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final (label, key, m) in _shortcuts)
              _Chip(label: label, onTap: () => _vm.shortcut(key, m)),
          ],
        ),
      ],
    );
  }

  static const _shortcuts = [
    ('Kopyala', 'c', {Modifier.ctrl}),
    ('Yapıştır', 'v', {Modifier.ctrl}),
    ('Kes', 'x', {Modifier.ctrl}),
    ('Geri al', 'z', {Modifier.ctrl}),
    ('Tümünü seç', 'a', {Modifier.ctrl}),
    ('Kaydet', 's', {Modifier.ctrl}),
    ('Pencere değiştir', Keys.tab, {Modifier.alt}),
    ('Masaüstü', 'd', {Modifier.win}),
    ('Yeni sekme', 't', {Modifier.ctrl}),
    ('Sekmeyi kapat', 'w', {Modifier.ctrl}),
  ];
}

/// WHOOP'taki "Ask anything" alanı: indigo gradyan çerçeveli hap.
class _TypeField extends StatelessWidget {
  const _TypeField({
    required this.controller,
    required this.focus,
    required this.onChanged,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final FocusNode focus;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    return Container(
      padding: const EdgeInsets.all(1.6),
      decoration: ShapeDecoration(
        shape: const StadiumBorder(),
        gradient: LinearGradient(
          colors: [
            p.indigo.withValues(alpha: 0.9),
            p.steel.withValues(alpha: 0.25),
          ],
        ),
      ),
      child: Container(
        decoration: ShapeDecoration(
          shape: const StadiumBorder(),
          color: Color.lerp(p.bgBottom, p.indigo, 0.08),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: TextField(
          controller: controller,
          focusNode: focus,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.send,
          style: const TextStyle(fontSize: 19),
          cursorColor: p.indigo,
          decoration: InputDecoration(
            filled: false,
            border: InputBorder.none,
            focusedBorder: InputBorder.none,
            hintText: 'Bilgisayara yaz…',
            hintStyle: TextStyle(color: p.muted, fontSize: 19),
            contentPadding: const EdgeInsets.symmetric(vertical: 20),
            suffixIcon: Icon(Icons.keyboard_return_rounded, color: p.muted),
            suffixIconConstraints: const BoxConstraints(minWidth: 24),
          ),
        ),
      ),
    );
  }
}

class _ModToggle extends StatelessWidget {
  const _ModToggle({
    required this.label,
    required this.on,
    required this.onTap,
  });

  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    return Material(
      color: on ? p.text : p.panelHigh,
      shape: StadiumBorder(side: BorderSide(color: on ? p.text : p.stroke)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: SizedBox(
          height: 48,
          child: Center(
            child: SectionLabel(
              label,
              size: 13,
              color: on ? p.bgBottom : p.text,
            ),
          ),
        ),
      ),
    );
  }
}

class _KeyGrid extends StatelessWidget {
  const _KeyGrid({required this.onKey});
  final ValueChanged<String> onKey;

  @override
  Widget build(BuildContext context) {
    Widget key(String k, {String? label, IconData? icon, int flex = 1}) =>
        Expanded(
          flex: flex,
          child: _KeyTile(label: label, icon: icon, onTap: () => onKey(k)),
        );
    const gap = SizedBox(width: 10);
    Widget row(List<Widget> keys) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          for (var i = 0; i < keys.length; i++) ...[if (i > 0) gap, keys[i]],
        ],
      ),
    );
    return Column(
      children: [
        row([
          key(Keys.escape, label: 'Esc'),
          key(Keys.tab, label: 'Tab'),
          key(Keys.delete, label: 'Del'),
          key(Keys.backspace, icon: Icons.backspace_outlined, flex: 2),
        ]),
        row([
          key(Keys.home, label: 'Home'),
          key(Keys.up, icon: Icons.keyboard_arrow_up_rounded),
          key(Keys.end, label: 'End'),
          key(Keys.enter, icon: Icons.keyboard_return_rounded, flex: 2),
        ]),
        row([
          key(Keys.left, icon: Icons.keyboard_arrow_left_rounded),
          key(Keys.down, icon: Icons.keyboard_arrow_down_rounded),
          key(Keys.right, icon: Icons.keyboard_arrow_right_rounded),
          key(Keys.space, label: 'Boşluk', flex: 2),
        ]),
      ],
    );
  }
}

class _KeyTile extends StatelessWidget {
  const _KeyTile({this.label, this.icon, required this.onTap});

  final String? label;
  final IconData? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    return Material(
      color: p.panelHigh,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          height: 54,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: p.stroke),
          ),
          child: icon != null
              ? Icon(icon, color: p.text, size: 24)
              : Text(
                  label!,
                  style: AppTheme.label(p, size: 13).copyWith(letterSpacing: 1),
                ),
        ),
      ),
    );
  }
}

/// WHOOP'taki öneri çipleri: beyaz hap, koyu yazı.
class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    return Material(
      color: p.text,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
          child: Text(
            label,
            style: TextStyle(
              color: p.bgBottom,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}
