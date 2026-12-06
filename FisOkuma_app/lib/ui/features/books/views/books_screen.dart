import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/repositories/ledger.dart';
import '../../../../domain/calendar.dart';
import '../../../../domain/models/company.dart';
import '../../../../domain/money.dart';
import '../../../../domain/reports.dart';
import '../../../core/format.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/parts.dart';
import 'assets_screen.dart';
import 'babs_calendar_screens.dart';
import 'statements_screen.dart';
import 'trial_screen.dart';
import 'vat_screen.dart';

/// Firmanın defterleri ve beyanları: KDV, mizan, tablolar, defter, Ba-Bs, takvim, demirbaş.
class BooksScreen extends StatelessWidget {
  const BooksScreen({super.key, required this.companyId});
  final String companyId;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final ledger = context.watch<Ledger>();
    final company = ledger.company(companyId);
    final docs = ledger.docsOf(companyId);
    final now = DateTime.now();
    final vat = vatMonths(docs, now).last;
    final rows = trialBalance(periodJournal(ledger, companyId, now));
    final inc = incomeStatement(rows);
    final lastMonth = DateTime(now.year, now.month - 1);
    final babsCount = babs(docs, lastMonth.year, lastMonth.month).length;
    final next = deadlines(now, company.bookType).firstOrNull;
    final assets = ledger.assetsOf(companyId);
    void push(Widget w) => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => w));

    Widget row(String title, String detail, Widget screen, {Color? tone}) => InkWell(
      onTap: () => push(screen),
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 13, 8, 13),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppText.row.copyWith(color: p.ink, fontWeight: FontWeight.w600)),
                  Text(detail, style: AppText.reason.copyWith(color: tone ?? p.muted)),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: p.badge),
          ],
        ),
      ),
    );

    return Scaffold(
      body: Column(
        children: [
          TopBar(title: 'Defter ve beyanlar', subtitle: company.name),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                const SectionLabel('BEYANLAR'),
                Panel(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Column(
                    children: [
                      row(
                        'KDV özeti',
                        vat.payable > 0 ? '${monthName(now.month)}: ödenecek ${tl(vat.payable)}' : '${monthName(now.month)}: devreden ${tl(vat.carryOut)}',
                        VatScreen(companyId: companyId),
                      ),
                      if (company.bookType != BookType.freelance)
                        row('Form Ba-Bs', '${monthName(lastMonth.month)}: $babsCount bildirim', BabsScreen(companyId: companyId)),
                      row(
                        'Vergi takvimi',
                        next == null ? 'Yaklaşan son gün yok' : '${next.title} · ${shortDay(next.date)}',
                        CalendarScreen(companyId: companyId),
                        tone: next != null && next.date.difference(now).inDays <= 7 ? p.warn : null,
                      ),
                    ],
                  ),
                ),
                const SectionLabel('DEFTERLER'),
                Panel(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Column(
                    children: [
                      if (company.bookType == BookType.balance) ...[
                        row('Mizan ve hesap ekstresi', '${rows.length} hesap · yıl başından', TrialScreen(companyId: companyId)),
                        row('Gelir tablosu ve bilanço', 'Ticari kâr ${tl(inc.profit)}', StatementsScreen(companyId: companyId)),
                      ] else
                        row(company.bookType.label, 'Ay ay gelir ve gider', BookScreen(companyId: companyId)),
                      row('Demirbaşlar', '${assets.length} kart', AssetsScreen(companyId: companyId)),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsets.fromLTRB(28, 10, 28, 0),
                  child: Text(
                    'Hesaplar müşavirin onayladığı belgelerden üretilir. Beyannameler e-Beyanname sistemiyle müşavirce verilir.',
                    style: AppText.reason.copyWith(color: p.muted, fontWeight: FontWeight.w500),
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
