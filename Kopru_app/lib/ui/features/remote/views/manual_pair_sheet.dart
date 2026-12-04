import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/surfaces.dart';
import '../view_models/remote_view_model.dart';

Future<void> showManualPairSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _ManualPairSheet(),
    );

/// QR okutulamıyorsa: bilgisayarın adresi + ekrandaki 6 hane.
class _ManualPairSheet extends ConsumerStatefulWidget {
  const _ManualPairSheet();

  @override
  ConsumerState<_ManualPairSheet> createState() => _ManualPairSheetState();
}

class _ManualPairSheetState extends ConsumerState<_ManualPairSheet> {
  final _address = TextEditingController();
  final _code = TextEditingController();

  static final _ipv4 = RegExp(r'^(\d{1,3}\.){3}\d{1,3}$');

  bool get _valid =>
      _ipv4.hasMatch(_address.text.trim()) && _code.text.length == 6;

  @override
  void dispose() {
    _address.dispose();
    _code.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_valid) return;
    Navigator.pop(context);
    ref
        .read(remoteViewModelProvider.notifier)
        .pairWithCode(_address.text, _code.text);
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
            'İkisi de bilgisayardaki Köprü penceresinde yazıyor.',
            style: TextStyle(color: p.muted, fontSize: 15),
          ),
          const SizedBox(height: 24),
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
