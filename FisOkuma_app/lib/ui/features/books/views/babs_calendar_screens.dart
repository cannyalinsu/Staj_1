import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/repositories/ledger.dart';
import '../../../../domain/calendar.dart';
import '../../../../domain/models/move.dart';
import '../../../../domain/money.dart';
import '../../../../domain/reports.dart';
import '../../../../domain/tax_rules.dart';
import '../../../core/format.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/parts.dart';
import 'books_parts.dart';

/// Form Ba (alışlar) ve Form Bs (satışlar) listesi.
class BabsScreen extends StatefulWidget {
  const BabsScreen({super.key, required this.companyId});
  final String companyId;

  @override
  State<BabsScreen> createState() => _BabsScreenState();
}

class _BabsScreenState extends State<BabsScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month - 1);

  @override
  Widget build(BuildContext context) {
    final ledger = context.watch<Ledger>();
    final rows = babs(ledger.docsOf(widget.companyId), _month.year, _month.month);
    final limit = TaxRules.forDate(_month).babsLimit;
    Widget section(String title, List<BabsRow> list) => Column(
      children: [
        SectionLabel(title),
        Panel(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          child: Column(
            children: [
              if (list.isEmpty) const AmountRow('Bildirilecek kayıt yok', 0),
              for (final r in list) AmountRow(r.name, r.base, detail: 'VKN ${r.taxId} · ${r.count} belge'),
            ],
          ),
        ),
      ],
    );
    return Scaffold(
      body: Column(
        children: [
          TopBar(title: 'Form Ba-Bs', subtitle: ledger.company(widget.companyId).name),
          MonthSwitcher(value: _month, onChanged: (v) => setState(() => _month = v)),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                section('FORM BA · ALIŞLAR', rows.where((r) => !r.sale).toList()),
                section('FORM BS · SATIŞLAR', rows.where((r) => r.sale).toList()),
                FootNote(
                  'Aynı kişiyle ayda KDV hariç ${tl(limit)} ve üstü işlemler listelenir; bildirim izleyen ayın sonuna kadar verilir. '
                  'Formların ${_month.year} yılındaki zorunluluğu ve sınırı müşavirce teyit edilmeli.',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Yaklaşan beyan ve bildirim son günleri.
class CalendarScreen extends StatelessWidget {
  const CalendarScreen({super.key, required this.companyId});
  final String companyId;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final ledger = context.watch<Ledger>();
    final company = ledger.company(companyId);
    final today = DateTime.now();
    final end = today.add(const Duration(days: 120));
    final list = [
      ...deadlines(today, company.bookType),
      // Açık çek ve senet vadeleri.
      for (final m in ledger.movesOf(companyId))
        if (m.method.paper && m.status == PaperStatus.open && m.due != null && !m.due!.isAfter(end))
          Deadline(m.due!, '${m.method.label} ${m.incoming ? 'tahsili' : 'ödemesi'}', '${m.partyName} · ${tl(m.amount)}'),
    ]..sort((a, b) => a.date.compareTo(b.date));
    final vat = vatMonths(ledger.docsOf(companyId), DateTime(today.year, today.month - 1));
    final lastVat = vat.isEmpty ? null : vat.last;
    return Scaffold(
      body: Column(
        children: [
          TopBar(title: 'Vergi takvimi', subtitle: company.name),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                Panel(
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                  child: Column(
                    children: [
                      for (final d in list)
                        Builder(builder: (context) {
                          final left = DateTime(d.date.year, d.date.month, d.date.day).difference(DateTime(today.year, today.month, today.day)).inDays;
                          final tone = left <= 3 ? p.err : (left <= 7 ? p.warn : p.muted);
                          final isVat = d.title.startsWith('KDV') && lastVat != null && d.date.month == (lastVat.month % 12) + 1;
                          return Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 52,
                                  child: Column(
                                    children: [
                                      Text('${d.date.day}', style: AppText.title.copyWith(color: p.ink, fontSize: 20)),
                                      Text(shortDay(d.date).split(' ').last, style: AppText.reason.copyWith(color: p.muted)),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(d.title, style: AppText.row.copyWith(color: p.ink)),
                                      Text(
                                        isVat ? '${d.detail} · ${lastVat.payable > 0 ? 'tahmini ${tl(lastVat.payable)}' : 'devreden ${tl(lastVat.carryOut)}'}' : d.detail,
                                        style: AppText.reason.copyWith(color: p.muted, fontWeight: FontWeight.w500),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(left == 0 ? 'bugün' : '$left gün', style: AppText.reason.copyWith(color: tone, fontSize: 13)),
                              ],
                            ),
                          );
                        }),
                    ],
                  ),
                ),
                const FootNote('Hafta sonuna düşen son gün pazartesiye kayar. Resmî tatiller ve süre uzatmaları ayrıca izlenmeli.'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
