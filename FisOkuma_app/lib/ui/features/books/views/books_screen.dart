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
import '../../../../domain/cari.dart';
import '../../../../domain/models/move.dart';
import '../../../../domain/payroll.dart';
import 'assets_screen.dart';
import 'cari_screens.dart';
import 'payroll_screen.dart';
import 'returns_screen.dart';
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
    final staff = ledger.employeesOf(companyId);
    final slips = payroll(staff, now.year, now.month);
    final cari = cariAccounts(docs, ledger.movesOf(companyId), company, config: ledger.posting);
    final receivable = cari.where((a) => a.balance > 0).fold(0.0, (x, a) => x + a.balance);
    final payableCari = cari.where((a) => a.balance < 0).fold(0.0, (x, a) => x - a.balance);
    final papers = ledger.movesOf(companyId).where((m) => m.method.paper && m.status == PaperStatus.open).toList()
      ..sort((a, b) => (a.due ?? a.date).compareTo(b.due ?? b.date));
    final nextPaper = papers.firstOrNull;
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
                      row('Beyanname taslakları', 'KDV-1 · Muhtasar ve SGK · PDF', ReturnsScreen(companyId: companyId)),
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
                const SectionLabel('PERSONEL VE CARİ'),
                Panel(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Column(
                    children: [
                      row(
                        'Bordro',
                        staff.isEmpty ? 'Personel kartı yok' : '${slips.length} çalışan · net ${tl(slips.fold(0.0, (a, s) => a + s.net))}',
                        PayrollScreen(companyId: companyId),
                      ),
                      row('Cari hesaplar', 'Alacak ${tl(receivable)} · borç ${tl(payableCari)}', CariScreen(companyId: companyId)),
                      row(
                        'Çek ve senetler',
                        nextPaper == null ? 'Açık kâğıt yok' : '${papers.length} açık · en yakın vade ${shortDay(nextPaper.due ?? nextPaper.date)}',
                        ChequesScreen(companyId: companyId),
                        tone: nextPaper != null && (nextPaper.due ?? nextPaper.date).difference(now).inDays <= 7 ? p.warn : null,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsets.fromLTRB(28, 10, 28, 0),
                  child: Text(
                    'Hesaplar müşavirin onayladığı belgelerden, bordrodan ve cari hareketlerden üretilir. Beyannameler e-Beyanname sistemiyle müşavirce verilir.',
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
