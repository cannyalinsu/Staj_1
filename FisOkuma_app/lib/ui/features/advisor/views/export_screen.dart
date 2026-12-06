import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../data/repositories/ledger.dart';
import '../../../../domain/export.dart';
import '../../../../domain/models/document.dart';
import '../../../../domain/money.dart';
import '../../../../domain/posting.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/doc_list.dart';
import '../../../core/widgets/parts.dart';
import '../../doc/views/doc_screen.dart';

/// Onaylanan belgelerin yevmiye dosyası.
class ExportScreen extends StatelessWidget {
  const ExportScreen({super.key, required this.companyId});
  final String companyId;

  Future<void> _export(BuildContext context, List<Doc> docs) async {
    final ledger = context.read<Ledger>();
    final company = ledger.company(companyId);
    final csv = journalCsv(docs, company, ledger.posting);
    final dir = await getTemporaryDirectory();
    final now = DateTime.now();
    final safe = company.name.replaceAll(RegExp(r'[^\wçğıöşüÇĞİÖŞÜ]+'), '_');
    final file = File(p.join(dir.path, 'yevmiye_${safe}_${now.year}${now.month.toString().padLeft(2, '0')}.csv'));
    await file.writeAsString(csv);
    final r = await SharePlus.instance.share(ShareParams(files: [XFile(file.path, mimeType: 'text/csv')], title: 'Yevmiye aktarımı'));
    if (!context.mounted || r.status == ShareResultStatus.dismissed) return;
    final mark = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Aktarıldı olarak işaretlensin mi?'),
        content: Text('${docs.length} belge onaylılar listesinden çıkar; mükellef "Kayda aktarıldı" görür.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Şimdi değil')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('İşaretle')),
        ],
      ),
    );
    if (mark == true) await ledger.setStatus([for (final d in docs) d.id!], DocStatus.exported);
  }

  @override
  Widget build(BuildContext context) {
    final pal = MizanPalette.of(context);
    final ledger = context.watch<Ledger>();
    final company = ledger.company(companyId);
    final all = ledger.docsOf(companyId);
    final ready = all.where((d) => d.status == DocStatus.approved).toList();
    final exported = all.where((d) => d.status == DocStatus.exported).length;
    final noLines = ready.where((d) => d.lines.isEmpty).length;
    var debit = 0.0;
    for (final d in ready) {
      debit += suggestEntries(d, company, config: ledger.posting).fold(0.0, (a, e) => a + e.debit);
    }
    return Scaffold(
      body: Column(
        children: [
          TopBar(title: 'Aktarım', subtitle: company.name),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 16),
              children: [
                Panel(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('AKTARIMA HAZIR', style: AppText.label.copyWith(color: pal.muted)),
                      const SizedBox(height: 4),
                      Text('${ready.length} belge', style: AppText.big.copyWith(color: pal.ink)),
                      Text('Yevmiye borç toplamı ${tl(r2(debit))}', style: AppText.body.copyWith(color: pal.ink2, fontSize: 14)),
                      if (exported > 0 || noLines > 0) ...[
                        Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Container(height: 1, color: pal.line)),
                        Wrap(
                          spacing: 16,
                          children: [
                            if (noLines > 0) Text('$noLines belgede KDV ayrımı yok, atlanır', style: AppText.reason.copyWith(color: pal.warn)),
                            if (exported > 0) Text('$exported belge daha önce aktarıldı', style: AppText.reason.copyWith(color: pal.ok)),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(28, 14, 28, 0),
                  child: Text(
                    'Dosya ; ayraçlı CSV\'dir, Excel\'de açılır. Muhasebe programının içe aktarma şablonu farklıysa sütunlar ona göre uyarlanır.',
                    style: AppText.body.copyWith(color: pal.ink2, fontSize: 14),
                  ),
                ),
                if (ready.isEmpty)
                  const EmptyNote(title: 'Onaylı belge yok', text: 'Kuyruktaki belgeleri onayladıkça burada toplanır.')
                else ...[
                  const SectionLabel('ONAYLANANLAR'),
                  DocGroups(
                    docs: ready,
                    reason: (d) => (d.category.label, pal.muted),
                    onTap: (d) => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => DocScreen(doc: d))),
                  ),
                ],
              ],
            ),
          ),
          BottomBar(
            label: 'Yevmiye dosyasını paylaş',
            onPressed: ready.length == noLines ? null : () => _export(context, ready),
          ),
        ],
      ),
    );
  }
}
