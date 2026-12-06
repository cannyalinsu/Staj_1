import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../data/repositories/ledger.dart';
import '../../../../data/services/pdf_service.dart';
import '../../../../domain/money.dart';
import '../../../../domain/payroll.dart';
import '../../../../domain/returns.dart';
import '../../../core/format.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/parts.dart';
import 'books_parts.dart';

enum _Kind { kdv, muhtasar }

/// KDV-1 ve Muhtasar-prim hizmet taslakları. Gönderilmez; müşavire ve e-Beyanname girişine yardım eder.
class ReturnsScreen extends StatefulWidget {
  const ReturnsScreen({super.key, required this.companyId});
  final String companyId;

  @override
  State<ReturnsScreen> createState() => _ReturnsScreenState();
}

class _ReturnsScreenState extends State<ReturnsScreen> {
  // Beyan edilen dönem genelde geçen aydır.
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month - 1);
  _Kind _kind = _Kind.kdv;
  bool _pending = false;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final ledger = context.watch<Ledger>();
    final company = ledger.company(widget.companyId);
    final docs = ledger.docsOf(widget.companyId);
    final r = _kind == _Kind.kdv
        ? kdvReturn(docs, _month.year, _month.month, pending: _pending)
        : muhtasarReturn(
            slips: payroll(ledger.employeesOf(widget.companyId), _month.year, _month.month),
            docs: docs,
            company: company,
            year: _month.year,
            month: _month.month,
          );
    return Scaffold(
      body: Column(
        children: [
          TopBar(
            title: 'Beyanname taslakları',
            subtitle: company.name,
            trailing: PopupMenuButton<int>(
              tooltip: 'Paylaş',
              icon: Icon(Icons.ios_share_rounded, color: p.ink),
              color: p.card,
              onSelected: (v) async {
                if (v == 0) {
                  await shareFile(await returnPdf(r, company), '${_kind.name}_${_month.year}_${_month.month}.pdf', 'application/pdf', title: r.title);
                } else {
                  await SharePlus.instance.share(ShareParams(text: r.asText(company.name, tl), title: r.title));
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 0, child: Text('PDF olarak')),
                PopupMenuItem(value: 1, child: Text('Metin olarak')),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: SegmentedButton<_Kind>(
              segments: const [
                ButtonSegment(value: _Kind.kdv, label: Text('KDV-1')),
                ButtonSegment(value: _Kind.muhtasar, label: Text('Muhtasar ve SGK')),
              ],
              selected: {_kind},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => _kind = s.first),
            ),
          ),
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
                      Text('ÖDENECEK VERGİ', style: AppText.label.copyWith(color: p.muted)),
                      const SizedBox(height: 4),
                      Text(tl(r.payable), style: AppText.big.copyWith(color: p.ink)),
                      Text('${r.period} dönemi · son gün ${dotDate(r.due)}', style: AppText.body.copyWith(color: p.ink2, fontSize: 14)),
                    ],
                  ),
                ),
                for (final s in r.sections) ...[
                  SectionLabel(s.title),
                  Panel(
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 6),
                    child: Column(
                      children: [
                        for (final row in s.rows)
                          row.amount != null
                              ? AmountRow(row.label, row.amount!, strong: row.strong)
                              : Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 7),
                                  child: Row(
                                    children: [
                                      Expanded(child: Text(row.label, style: AppText.row.copyWith(color: p.ink, fontSize: 15, fontWeight: FontWeight.w500))),
                                      Text('${row.count}', style: AppText.amount.copyWith(color: p.ink, fontSize: 15)),
                                    ],
                                  ),
                                ),
                      ],
                    ),
                  ),
                ],
                if (_kind == _Kind.kdv)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(28, 12, 10, 0),
                    child: Row(
                      children: [
                        Expanded(child: Text('Onay bekleyenleri de say (tahmin)', style: AppText.row.copyWith(color: p.ink, fontSize: 15))),
                        Switch(value: _pending, onChanged: (v) => setState(() => _pending = v)),
                      ],
                    ),
                  ),
                FootNote(
                  _kind == _Kind.kdv
                      ? 'Taslaktır; uygulama beyanname göndermez. Tevkifat, istisna, iade ve ihracat satırları dahil değildir. Müşavir kontrol edip e-Beyanname ile verir.'
                      : 'Taslaktır. Ücretler bordrodan, stopajlar onaylı serbest meslek ve kira belgelerinden gelir. SGK bildirimi ve prim ödemesi ayrıca yapılır.',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
