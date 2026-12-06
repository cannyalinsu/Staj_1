import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/repositories/ledger.dart';
import '../../../../domain/models/company.dart';
import '../../../../domain/reports.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/parts.dart';
import 'books_parts.dart';
import 'trial_screen.dart';

/// Basit gelir tablosu ve bilanço (yıl başından seçilen ay sonuna).
class StatementsScreen extends StatefulWidget {
  const StatementsScreen({super.key, required this.companyId});
  final String companyId;

  @override
  State<StatementsScreen> createState() => _StatementsScreenState();
}

class _StatementsScreenState extends State<StatementsScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final ledger = context.watch<Ledger>();
    final rows = trialBalance(periodJournal(ledger, widget.companyId, _month));
    final inc = incomeStatement(rows);
    final bal = balanceSheet(rows);
    return Scaffold(
      body: Column(
        children: [
          TopBar(title: 'Mali tablolar', subtitle: '${ledger.company(widget.companyId).name} · yıl başından'),
          MonthSwitcher(value: _month, onChanged: (v) => setState(() => _month = v)),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                const SectionLabel('GELİR TABLOSU'),
                Panel(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                  child: Column(
                    children: [
                      AmountRow('Net satışlar', inc.sales),
                      AmountRow('Faaliyet giderleri', -inc.expenses, detail: 'Amortisman dahil'),
                      AmountRow('Kanunen kabul edilmeyen gider', -inc.kkeg),
                      const Rule(),
                      AmountRow('Ticari kâr', inc.profit, strong: true, color: inc.profit >= 0 ? p.ok : p.err),
                      AmountRow('Mali kâr (KKEG eklenmiş)', inc.taxable, detail: 'Geçici vergi matrahına esas'),
                    ],
                  ),
                ),
                const SectionLabel('BİLANÇO'),
                Panel(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                  child: Column(
                    children: [
                      for (final g in ['1', '2']) AmountRow(balanceGroups[g]!, bal.groups[g]!),
                      const Rule(),
                      AmountRow('Aktif toplamı', bal.assets, strong: true),
                      const SizedBox(height: 10),
                      for (final g in ['3', '4', '5']) AmountRow(balanceGroups[g]!, bal.groups[g]!),
                      AmountRow('Dönem kârı / zararı', bal.result),
                      const Rule(),
                      AmountRow('Pasif toplamı', bal.liabilities, strong: true),
                    ],
                  ),
                ),
                const FootNote(
                  'Açılış bilançosu girilmediği için yalnız bu yılın hareketlerini gösterir. Satılan malın maliyeti dönem sonu stok sayımıyla belirlenir; ticari mal alışları stokta (153) durur.',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// İşletme hesabı / serbest meslek defteri: ay ay gelir ve gider.
class BookScreen extends StatefulWidget {
  const BookScreen({super.key, required this.companyId});
  final String companyId;

  @override
  State<BookScreen> createState() => _BookScreenState();
}

class _BookScreenState extends State<BookScreen> {
  int _year = DateTime.now().year;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final ledger = context.watch<Ledger>();
    final company = ledger.company(widget.companyId);
    final months = bookSummary(ledger.docsOf(widget.companyId), _year);
    final income = months.fold(0.0, (a, m) => a + m.income), expense = months.fold(0.0, (a, m) => a + m.expense);
    const names = ['Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran', 'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık'];
    return Scaffold(
      body: Column(
        children: [
          TopBar(title: company.bookType.label, subtitle: company.name),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(onPressed: () => setState(() => _year--), icon: Icon(Icons.chevron_left_rounded, color: p.ink)),
              Text('$_year', style: AppText.row.copyWith(color: p.ink, fontWeight: FontWeight.w700)),
              IconButton(
                onPressed: _year >= DateTime.now().year ? null : () => setState(() => _year++),
                icon: Icon(Icons.chevron_right_rounded, color: _year >= DateTime.now().year ? p.line : p.ink),
              ),
            ],
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                Panel(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                  child: Column(
                    children: [
                      AmountRow(company.bookType == BookType.freelance ? 'Hasılat' : 'Gelir', income),
                      AmountRow('Gider', -expense),
                      const Rule(),
                      AmountRow('Fark', income - expense, strong: true, color: income >= expense ? p.ok : p.err),
                    ],
                  ),
                ),
                const SectionLabel('AYLAR'),
                Panel(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                  child: Column(
                    children: [
                      for (final m in months.where((m) => m.income != 0 || m.expense != 0))
                        AmountRow(names[m.month - 1], m.income - m.expense, detail: 'Gelir ${_short(m.income)} · gider ${_short(m.expense)}'),
                      if (months.every((m) => m.income == 0 && m.expense == 0)) const AmountRow('Kayıt yok', 0),
                    ],
                  ),
                ),
                const FootNote('KDV hariç tutarlar. Ticari mal alışları gider sütununda görünür; yıl sonu stok farkı ayrıca düzeltilir.'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _short(double v) => v.round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
}
