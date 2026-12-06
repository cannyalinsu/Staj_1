import 'package:material_ui/material_ui.dart';

import '../../../../domain/money.dart';
import '../../../core/format.dart';
import '../../../core/themes/app_theme.dart';

/// Ay seçici: ‹ Aralık 2026 ›. Gelecek aya geçilmez.
class MonthSwitcher extends StatelessWidget {
  const MonthSwitcher({super.key, required this.value, required this.onChanged});
  final DateTime value;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final now = DateTime.now();
    final atEnd = value.year == now.year && value.month == now.month;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            tooltip: 'Önceki ay',
            onPressed: () => onChanged(DateTime(value.year, value.month - 1)),
            icon: Icon(Icons.chevron_left_rounded, color: p.ink),
          ),
          SizedBox(
            width: 160,
            child: Text(monthYear(value), textAlign: TextAlign.center, style: AppText.row.copyWith(color: p.ink, fontWeight: FontWeight.w700)),
          ),
          IconButton(
            tooltip: 'Sonraki ay',
            onPressed: atEnd ? null : () => onChanged(DateTime(value.year, value.month + 1)),
            icon: Icon(Icons.chevron_right_rounded, color: atEnd ? p.line : p.ink),
          ),
        ],
      ),
    );
  }
}

/// Etiket solda, tutar sağda satır.
class AmountRow extends StatelessWidget {
  const AmountRow(this.label, this.amount, {super.key, this.strong = false, this.color, this.detail});
  final String label;
  final double amount;
  final bool strong;
  final Color? color;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: AppText.row.copyWith(color: p.ink, fontSize: 15, fontWeight: strong ? FontWeight.w700 : FontWeight.w500)),
                if (detail != null) Text(detail!, style: AppText.reason.copyWith(color: p.muted, fontWeight: FontWeight.w500)),
              ],
            ),
          ),
          Text(
            tl(amount),
            style: AppText.amount.copyWith(color: color ?? p.ink, fontSize: strong ? 17 : 15, fontWeight: strong ? FontWeight.w800 : FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

/// İnce ayraç.
class Rule extends StatelessWidget {
  const Rule({super.key});

  @override
  Widget build(BuildContext context) =>
      Container(height: 1, color: MizanPalette.of(context).line, margin: const EdgeInsets.symmetric(vertical: 4));
}

/// Kartın altındaki küçük açıklama.
class FootNote extends StatelessWidget {
  const FootNote(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 10, 28, 0),
      child: Text(text, style: AppText.reason.copyWith(color: p.muted, fontWeight: FontWeight.w500, height: 1.4)),
    );
  }
}
