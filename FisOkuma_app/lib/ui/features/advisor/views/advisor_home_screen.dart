import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/repositories/ledger.dart';
import '../../../../domain/checks.dart';
import '../../../../domain/models/company.dart';
import '../../../core/format.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/parts.dart';
import '../../settings/views/settings_sheet.dart';
import '../../start/views/company_form_screen.dart';
import '../../start/views/invite_sheets.dart';
import 'queue_screen.dart';

/// Müşavirin ana ekranı: tüm mükelleflerin bekleyen belgeleri.
/// Geniş ekranda (web masası) sol sütundur: [onOpen] açılan sayfayı sağ bölmeye verir, [selected] vurgulanır.
class AdvisorHomeScreen extends StatelessWidget {
  const AdvisorHomeScreen({super.key, this.selected, this.onOpen});

  final String? selected;
  final void Function(Widget page, {String? companyId})? onOpen;

  /// Firmanın kuyruğundaki belgelerin en ağır sorun düzeyine göre sayısı.
  static ({int err, int warn, int ok}) _counts(Ledger l, Company c) {
    var err = 0, warn = 0, ok = 0;
    for (final d in l.queueOf(c.id!)) {
      final issues = l.issues(d);
      if (issues.any((i) => i.level == Level.error)) {
        err++;
      } else if (issues.any((i) => i.level == Level.warning)) {
        warn++;
      } else {
        ok++;
      }
    }
    return (err: err, warn: warn, ok: ok);
  }

  Future<void> _add(BuildContext context) async {
    final code = await showModalBottomSheet<bool>(
      context: context,
      builder: (c) {
        final p = MizanPalette.of(c);
        Widget row(bool v, String t, String s) => ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 4),
          title: Text(
            t,
            style: AppText.row.copyWith(color: p.ink, fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            s,
            style: AppText.reason.copyWith(color: p.muted, fontWeight: FontWeight.w500),
          ),
          onTap: () => Navigator.pop(c, v),
        );
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Mükellef ekle', style: AppText.title.copyWith(color: p.ink, fontSize: 19)),
              const SizedBox(height: 8),
              row(false, 'Firmayı ben tanımlayayım', 'Sonra kuyruktaki menüden mükellefi davet et.'),
              row(true, 'Mükellefin kodunu gir', 'Firmasını kendisi açtıysa senden kod ister.'),
              const SizedBox(height: 12),
            ],
          ),
        );
      },
    );
    if (code == null || !context.mounted) return;
    if (code) {
      await showJoin(context);
    } else {
      await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const CompanyFormScreen()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final ledger = context.watch<Ledger>();
    final rows = [for (final c in ledger.companies) (c, _counts(ledger, c))];
    final err = rows.fold(0, (a, r) => a + r.$2.err);
    final warn = rows.fold(0, (a, r) => a + r.$2.warn);
    final ok = rows.fold(0, (a, r) => a + r.$2.ok);
    final total = err + warn + ok;
    void push(Widget w, {String? companyId}) =>
        onOpen != null ? onOpen!(w, companyId: companyId) : Navigator.push(context, MaterialPageRoute<void>(builder: (_) => w));

    return Scaffold(
      body: Column(
        children: [
          TopBar(
            title: 'Mükelleflerim',
            subtitle: monthYear(DateTime.now()),
            back: false,
            leading: IconButton(
              tooltip: 'Ayarlar',
              onPressed: () => showSettings(context),
              icon: Icon(Icons.tune_rounded, color: p.ink),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 16),
              children: [
                Panel(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('KONTROL BEKLEYEN', style: AppText.label.copyWith(color: p.muted)),
                      const SizedBox(height: 4),
                      Text('$total belge', style: AppText.big.copyWith(color: p.ink)),
                      if (total > 0) ...[
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: SizedBox(
                            height: 8,
                            child: Row(
                              spacing: 3,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (err > 0)
                                  Expanded(
                                    flex: err,
                                    child: ColoredBox(color: p.err),
                                  ),
                                if (warn > 0)
                                  Expanded(
                                    flex: warn,
                                    child: ColoredBox(color: p.warn),
                                  ),
                                if (ok > 0)
                                  Expanded(
                                    flex: ok,
                                    child: ColoredBox(color: p.ok),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 16,
                          children: [
                            Text('$err sorunlu', style: AppText.reason.copyWith(color: p.err)),
                            Text('$warn dikkat', style: AppText.reason.copyWith(color: p.warn)),
                            Text('$ok hazır', style: AppText.reason.copyWith(color: p.ok)),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SectionLabel('MÜKELLEFLER'),
                if (rows.isEmpty)
                  const EmptyNote(title: 'Mükellef yok', text: 'Mükellef ekle; belgelerini gönderdikçe kuyruğa düşer.')
                else
                  Panel(
                    padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                    child: Column(
                      children: [
                        for (final (c, n) in rows)
                          Material(
                            color: c.id == selected ? p.accentSoft : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () => push(QueueScreen(companyId: c.id!), companyId: c.id),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
                                child: Row(
                                  children: [
                                    LetterBadge(upTr(c.name.characters.first)),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            c.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: AppText.row.copyWith(color: p.ink),
                                          ),
                                          Text(
                                            n.err > 0
                                                ? '${n.err} sorunlu belge'
                                                : (n.warn > 0 ? '${n.warn} belgede dikkat' : c.bookType.label),
                                            style: AppText.reason.copyWith(color: n.err > 0 ? p.err : (n.warn > 0 ? p.warn : p.muted)),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Text(
                                      '${n.err + n.warn + n.ok}',
                                      style: AppText.amount.copyWith(color: n.err + n.warn + n.ok == 0 ? p.badge : p.ink),
                                    ),
                                    Icon(Icons.chevron_right_rounded, color: p.badge),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          BottomBar(label: 'Mükellef ekle', onPressed: ledger.cloud ? () => _add(context) : () => push(const CompanyFormScreen())),
        ],
      ),
    );
  }
}
