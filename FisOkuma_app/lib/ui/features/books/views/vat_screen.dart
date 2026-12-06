import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/repositories/ledger.dart';
import '../../../../domain/calendar.dart';
import '../../../../domain/money.dart';
import '../../../../domain/reports.dart';
import '../../../core/format.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/parts.dart';
import 'books_parts.dart';

/// Aylık KDV hesabı: hesaplanan − indirilecek − devreden = ödenecek ya da devreden.
class VatScreen extends StatefulWidget {
  const VatScreen({super.key, required this.companyId});
  final String companyId;

  @override
  State<VatScreen> createState() => _VatScreenState();
}

class _VatScreenState extends State<VatScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  bool _pending = false;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final ledger = context.watch<Ledger>();
    final months = vatMonths(ledger.docsOf(widget.companyId), _month, pending: _pending);
    final m = months.lastWhere((x) => x.year == _month.year && x.month == _month.month, orElse: () => VatMonth(_month.year, _month.month));
    final due = workday(DateTime(_month.year, _month.month + 1, 28));
    final rates = m.calculated.keys.toList()..sort();
    return Scaffold(
      body: Column(
        children: [
          TopBar(title: 'KDV özeti', subtitle: ledger.company(widget.companyId).name),
          MonthSwitcher(value: _month, onChanged: (v) => setState(() => _month = v)),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                Panel(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(m.payable > 0 ? 'ÖDENECEK KDV' : 'SONRAKİ AYA DEVREDEN', style: AppText.label.copyWith(color: p.muted)),
                      const SizedBox(height: 4),
                      Text(tl(m.payable > 0 ? m.payable : m.carryOut), style: AppText.big.copyWith(color: m.payable > 0 ? p.ink : p.ok)),
                      Text('Beyan ve ödeme son gün ${dotDate(due)}', style: AppText.body.copyWith(color: p.ink2, fontSize: 14)),
                    ],
                  ),
                ),
                const SectionLabel('HESAPLANAN KDV (SATIŞLAR)'),
                Panel(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                  child: Column(
                    children: [
                      if (rates.isEmpty) const AmountRow('Bu ay satış yok', 0),
                      for (final r in rates)
                        AmountRow('%$r', m.calculated[r]!.vat, detail: 'Matrah ${tl(m.calculated[r]!.base)}'),
                      const Rule(),
                      AmountRow('Toplam', m.calculatedTotal, strong: true),
                    ],
                  ),
                ),
                const SectionLabel('İNDİRİMLER'),
                Panel(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                  child: Column(
                    children: [
                      AmountRow('Bu ayın indirilecek KDV\'si', m.deductible, detail: 'Alış belgeleri'),
                      AmountRow('Önceki aydan devreden', m.carryIn),
                      const Rule(),
                      AmountRow('Toplam indirim', m.deductible + m.carryIn, strong: true),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 10, 0),
                  child: Row(
                    children: [
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text('Onay bekleyenleri de say (tahmin)', style: AppText.row.copyWith(color: p.ink, fontSize: 15)),
                      ),
                      Switch(value: _pending, onChanged: (v) => setState(() => _pending = v)),
                    ],
                  ),
                ),
                const FootNote(
                  'Yalnız müşavirin onayladığı belgeler sayılır. Tevkifat, ihracat, iade ve indirimli oran iadesi bu ön hesaba dahil değildir; beyanname müşavirce hazırlanır.',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
