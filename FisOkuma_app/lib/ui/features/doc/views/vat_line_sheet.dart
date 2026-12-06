import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/document.dart';
import '../../../../domain/money.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/fields.dart';

/// Bir KDV satırını ekler/düzenler. Sonuç: (değişti, satır|null=sil).
class VatLineSheet extends StatefulWidget {
  const VatLineSheet({super.key, this.line});
  final VatLine? line;

  @override
  State<VatLineSheet> createState() => _VatLineSheetState();
}

class _VatLineSheetState extends State<VatLineSheet> {
  late int _rate = widget.line?.rate ?? 20;
  late final _gross = TextEditingController(text: widget.line == null ? '' : tl(widget.line!.gross, symbol: false));

  @override
  void dispose() {
    _gross.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final gross = parseAmount(_gross.text);
    final line = gross == null ? null : VatLine.fromGross(_rate, gross);
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, MediaQuery.viewInsetsOf(context).bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.line == null ? 'KDV oranı ekle' : 'KDV satırı', textAlign: TextAlign.center, style: AppText.title.copyWith(color: p.ink, fontSize: 19)),
          const SizedBox(height: 14),
          SegmentedButton<int>(
            segments: [for (final r in const [0, 1, 10, 20]) ButtonSegment(value: r, label: Text('%$r'))],
            selected: {_rate},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() => _rate = s.first),
          ),
          const SizedBox(height: 8),
          LabeledField(
            label: 'BU ORANDAKİ KDV DAHİL TUTAR',
            controller: _gross,
            hint: '0,00',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
          ),
          if (line != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('Matrah ${tl(line.base)} · KDV ${tl(line.vat)}', style: AppText.reason.copyWith(color: p.ink2)),
            ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: line == null ? null : () => Navigator.pop(context, (true, line)),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), backgroundColor: p.accent),
            child: Text('Tamam', style: AppText.button.copyWith(fontSize: 16)),
          ),
          if (widget.line != null)
            TextButton(
              onPressed: () => Navigator.pop(context, (true, null)),
              style: TextButton.styleFrom(foregroundColor: p.err, minimumSize: const Size(48, 48)),
              child: const Text('Bu satırı sil'),
            ),
        ],
      ),
    );
  }
}
