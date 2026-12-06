import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../data/repositories/ledger.dart';
import '../../../../data/services/pdf_service.dart' show shareTarget;
import '../../../../domain/export.dart';
import '../../../../domain/models/document.dart';
import '../../../../domain/money.dart';
import '../../../../domain/posting.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/doc_list.dart';
import '../../../core/widgets/parts.dart';
import '../../doc/views/doc_screen.dart';
import 'export_layout_screen.dart';

/// Onaylanan belgelerin yevmiye dosyası.
class ExportScreen extends StatelessWidget {
  const ExportScreen({super.key, required this.companyId});
  final String companyId;

  Future<void> _export(BuildContext context, List<Doc> docs) async {
    final ledger = context.read<Ledger>();
    final company = ledger.company(companyId);
    final layout = ledger.exportLayout;
    final texts = journalFiles(docs, company, ledger.posting, layout);
    final now = DateTime.now();
    final stem = 'yevmiye_${company.name}_${now.year}${now.month.toString().padLeft(2, '0')}';
    final files = <XFile>[];
    for (final (i, t) in texts.indexed) {
      // Program dosya başına sınırlı fiş alır; fazlası _2, _3 diye ayrı dosyaya gider.
      final file = await shareTarget(texts.length == 1 ? '$stem.csv' : '${stem}_${i + 1}.csv');
      await file.writeAsBytes(exportBytes(t, cp1254: layout.cp1254));
      files.add(XFile(file.path, mimeType: 'text/csv'));
    }
    final r = await SharePlus.instance.share(ShareParams(files: files, title: 'Yevmiye aktarımı'));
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

  static String _describe(ExportLayout l) {
    final name = switch (l.copyWith(accountMap: const {}).encode()) {
      final s when s == ExportLayout.fisAktarim.encode() => 'Fiş aktarımı',
      final s when s == ExportLayout.general.encode() => 'Genel yevmiye',
      _ => 'Ayarlanmış biçim',
    };
    final sep = switch (l.separator) {
      ';' => 'noktalı virgül',
      ',' => 'virgül',
      '\t' => 'sekme',
      final s => s,
    };
    return [
      name,
      '${l.columns.length} sütun, $sep ayraç',
      if (l.maxFis > 0) 'dosya başına ${l.maxFis} fiş',
      if (l.accountMap.isNotEmpty) '${l.accountMap.length} hesap eşlendi',
    ].join(' · ');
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
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Container(height: 1, color: pal.line),
                        ),
                        Wrap(
                          spacing: 16,
                          children: [
                            if (noLines > 0)
                              Text('$noLines belgede KDV ayrımı yok, atlanır', style: AppText.reason.copyWith(color: pal.warn)),
                            if (exported > 0) Text('$exported belge daha önce aktarıldı', style: AppText.reason.copyWith(color: pal.ok)),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Panel(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Material(
                    type: MaterialType.transparency,
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                      title: Text(
                        'Dosya biçimi',
                        style: AppText.row.copyWith(color: pal.ink, fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        _describe(ledger.exportLayout),
                        style: AppText.reason.copyWith(color: pal.muted, fontWeight: FontWeight.w500),
                      ),
                      trailing: Icon(Icons.chevron_right_rounded, color: pal.muted),
                      onTap: () =>
                          Navigator.push(context, MaterialPageRoute<void>(builder: (_) => ExportLayoutScreen(companyId: companyId))),
                    ),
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
          BottomBar(label: 'Yevmiye dosyasını paylaş', onPressed: ready.length == noLines ? null : () => _export(context, ready)),
        ],
      ),
    );
  }
}
