import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/net/discovery.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/surfaces.dart';
import '../view_models/remote_view_model.dart';

Future<void> showManualPairSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _ManualPairSheet(),
    );

/// QR okutulamıyorsa: bilgisayarın adresi + ekrandaki 6 hane. Açılınca
/// ağda Köprü'leri arar; bulunana dokunmak adresi doldurur.
class _ManualPairSheet extends ConsumerStatefulWidget {
  const _ManualPairSheet();

  @override
  ConsumerState<_ManualPairSheet> createState() => _ManualPairSheetState();
}

class _ManualPairSheetState extends ConsumerState<_ManualPairSheet> {
  final _address = TextEditingController();
  final _code = TextEditingController();
  final _codeFocus = FocusNode();
  List<FoundHost>? _found;
  FoundHost? _picked;

  @override
  void initState() {
    super.initState();
    _scan();
  }

  Future<void> _scan() async {
    // Adı yalnız "Telefon ekle" açık bilgisayarlar söyler.
    final found = [
      for (final h in await const Discovery().scan())
        if (h.name != null) h,
    ];
    if (mounted) setState(() => _found = found);
  }

  void _pick(FoundHost h) {
    _address.text = h.address;
    setState(() => _picked = h);
    _codeFocus.requestFocus();
  }

  static final _ipv4 = RegExp(r'^(\d{1,3}\.){3}\d{1,3}$');

  bool get _valid =>
      _ipv4.hasMatch(_address.text.trim()) && _code.text.length == 6;

  @override
  void dispose() {
    _address.dispose();
    _code.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_valid) return;
    Navigator.pop(context);
    ref
        .read(remoteViewModelProvider.notifier)
        .pairWithCode(
          _address.text,
          _code.text,
          port: _picked?.address == _address.text.trim() ? _picked!.port : null,
        );
  }

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLabel('Kodla bağlan', size: 15),
          const SizedBox(height: 8),
          Text(
            'Bilgisayarda "Telefon ekle"ye basınca ikisi de görünür.',
            style: TextStyle(color: p.muted, fontSize: 15),
          ),
          const SizedBox(height: 20),
          _Nearby(found: _found, picked: _picked, onPick: _pick),
          const SizedBox(height: 16),
          TextField(
            controller: _address,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[\d.]')),
            ],
            textInputAction: TextInputAction.next,
            onChanged: (_) => setState(() {}),
            style: AppTheme.number(p, 24),
            decoration: const InputDecoration(
              labelText: 'Bilgisayarın adresi',
              hintText: '192.168.1.20',
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _code,
            focusNode: _codeFocus,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6),
            ],
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _submit(),
            textAlign: TextAlign.center,
            style: AppTheme.number(p, 40).copyWith(letterSpacing: 14),
            decoration: const InputDecoration(hintText: '······'),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: PillButton(
              label: 'Bağlan',
              solid: true,
              onPressed: _valid ? _submit : null,
            ),
          ),
        ],
      ),
    );
  }
}

/// Ağda bulunan bilgisayarlar: aranırken ince bir çizgi, sonra adlarıyla
/// seçilebilir haplar.
class _Nearby extends StatelessWidget {
  const _Nearby({
    required this.found,
    required this.picked,
    required this.onPick,
  });

  final List<FoundHost>? found;
  final FoundHost? picked;
  final ValueChanged<FoundHost> onPick;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    final list = found;
    if (list == null) {
      return Row(
        children: [
          SizedBox.square(
            dimension: 14,
            child: CircularProgressIndicator(strokeWidth: 2, color: p.muted),
          ),
          const SizedBox(width: 10),
          SectionLabel('Ağda aranıyor', size: 12, color: p.muted),
        ],
      );
    }
    if (list.isEmpty) {
      return Text(
        'Ağda bulunamadı. Bilgisayarda "Telefon ekle"ye bas ya da adresi elle yaz.',
        style: TextStyle(color: p.faint, fontSize: 14),
      );
    }
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final h in list)
          Material(
            color: identical(h, picked) ? p.text : p.panelHigh,
            shape: StadiumBorder(
              side: BorderSide(color: identical(h, picked) ? p.text : p.stroke),
            ),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: () => onPick(h),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 9, 16, 9),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.desktop_windows_outlined,
                      size: 16,
                      color: identical(h, picked) ? p.bgBottom : p.electric,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      h.name!,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: identical(h, picked) ? p.bgBottom : p.text,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
