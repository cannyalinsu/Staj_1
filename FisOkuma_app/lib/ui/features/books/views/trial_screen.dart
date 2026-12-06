import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/repositories/ledger.dart';
import '../../../../domain/money.dart';
import '../../../../domain/posting.dart';
import '../../../../domain/reports.dart';
import '../../../core/format.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/parts.dart';
import 'books_parts.dart';

/// Dönem yevmiyesi: yıl başından seçilen ay sonuna (ya da yalnız o ay).
List<JournalLine> periodJournal(Ledger ledger, String companyId, DateTime month, {bool onlyMonth = false}) => journal(
  docs: ledger.docsOf(companyId),
  assets: ledger.assetsOf(companyId),
  company: ledger.company(companyId),
  config: ledger.posting,
  employees: ledger.employeesOf(companyId),
  moves: ledger.movesOf(companyId),
  from: onlyMonth ? DateTime(month.year, month.month) : DateTime(month.year),
  to: DateTime(month.year, month.month + 1, 0, 23, 59),
);

/// Mizan: hesap başına borç, alacak, bakiye. Satıra dokununca hesap ekstresi.
class TrialScreen extends StatefulWidget {
  const TrialScreen({super.key, required this.companyId});
  final String companyId;

  @override
  State<TrialScreen> createState() => _TrialScreenState();
}

class _TrialScreenState extends State<TrialScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  bool _onlyMonth = false;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final ledger = context.watch<Ledger>();
    final lines = periodJournal(ledger, widget.companyId, _month, onlyMonth: _onlyMonth);
    final rows = trialBalance(lines);
    final debit = r2(rows.fold(0.0, (a, r) => a + r.debit)), credit = r2(rows.fold(0.0, (a, r) => a + r.credit));
    final head = AppText.label.copyWith(color: p.muted);
    final num = AppText.amount.copyWith(color: p.ink, fontSize: 14, fontWeight: FontWeight.w600);
    Widget row(Widget a, Widget b, Widget c, Widget d) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: 4, child: a),
        Expanded(flex: 3, child: Align(alignment: Alignment.centerRight, child: b)),
        Expanded(flex: 3, child: Align(alignment: Alignment.centerRight, child: c)),
        Expanded(flex: 3, child: Align(alignment: Alignment.centerRight, child: d)),
      ],
    );
    return Scaffold(
      body: Column(
        children: [
          TopBar(title: 'Mizan', subtitle: ledger.company(widget.companyId).name),
          MonthSwitcher(value: _month, onChanged: (v) => setState(() => _month = v)),
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Yıl başından')),
                ButtonSegment(value: true, label: Text('Yalnız bu ay')),
              ],
              selected: {_onlyMonth},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => _onlyMonth = s.first),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                if (rows.isEmpty)
                  const EmptyNote(title: 'Kayıt yok', text: 'Müşavirin onayladığı belgeler ve yıl sonu amortismanları burada toplanır.')
                else
                  Panel(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                    child: Column(
                      children: [
                        row(Text('HESAP', style: head), Text('BORÇ', style: head), Text('ALACAK', style: head), Text('BAKİYE', style: head)),
                        const SizedBox(height: 4),
                        for (final r in rows)
                          InkWell(
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => AccountScreen(companyId: widget.companyId, account: r.account, month: _month, onlyMonth: _onlyMonth),
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: row(
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(r.account, style: num.copyWith(fontWeight: FontWeight.w800, color: p.accent)),
                                    Text(r.name, maxLines: 2, style: AppText.reason.copyWith(color: p.muted, fontWeight: FontWeight.w500, fontSize: 11.5)),
                                  ],
                                ),
                                Text(r.debit == 0 ? '' : tl(r.debit, symbol: false), style: num),
                                Text(r.credit == 0 ? '' : tl(r.credit, symbol: false), style: num),
                                Text('${tl(r.balance.abs(), symbol: false)} ${r.balance >= 0 ? 'B' : 'A'}', style: num.copyWith(fontWeight: FontWeight.w700)),
                              ),
                            ),
                          ),
                        const Rule(),
                        row(
                          Text(near(debit, credit, tol: 0.001) ? 'Denk' : 'Denk değil',
                              style: AppText.reason.copyWith(color: near(debit, credit, tol: 0.001) ? p.ok : p.err)),
                          Text(tl(debit, symbol: false), style: num.copyWith(fontWeight: FontWeight.w800)),
                          Text(tl(credit, symbol: false), style: num.copyWith(fontWeight: FontWeight.w800)),
                          const SizedBox(),
                        ),
                      ],
                    ),
                  ),
                const FootNote('B: borç bakiyesi, A: alacak bakiyesi. Açılış kaydı ve onay bekleyen belgeler dahil değildir.'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Hesap ekstresi (büyük defter sayfası), yürüyen bakiyeyle.
class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key, required this.companyId, required this.account, required this.month, required this.onlyMonth});
  final String companyId;
  final String account;
  final DateTime month;
  final bool onlyMonth;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final ledger = context.watch<Ledger>();
    final rows = ledgerOf(periodJournal(ledger, companyId, month, onlyMonth: onlyMonth), account);
    final num = AppText.amount.copyWith(color: p.ink, fontSize: 14, fontWeight: FontWeight.w600);
    return Scaffold(
      body: Column(
        children: [
          TopBar(title: '$account ${accountNames[account] ?? ''}', subtitle: 'Hesap ekstresi · ${monthYear(month)}'),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                Panel(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Column(
                    children: [
                      for (final (l, balance) in rows)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(l.text, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.row.copyWith(color: p.ink, fontSize: 15)),
                                    Text('${dotDate(l.date)}${l.entry.note == null ? '' : ' · ${l.entry.note}'}',
                                        style: AppText.reason.copyWith(color: p.muted, fontWeight: FontWeight.w500)),
                                  ],
                                ),
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    l.entry.debit > 0 ? '+${tl(l.entry.debit, symbol: false)}' : '−${tl(l.entry.credit, symbol: false)}',
                                    style: num.copyWith(color: l.entry.debit > 0 ? p.ink : p.ink2),
                                  ),
                                  Text('${tl(balance.abs(), symbol: false)} ${balance >= 0 ? 'B' : 'A'}',
                                      style: AppText.reason.copyWith(color: p.muted)),
                                ],
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
