import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/repositories/ledger.dart';
import '../../../../data/services/scan_service.dart';
import '../../../../domain/models/document.dart';
import '../../../core/themes/app_theme.dart';
import 'doc_screen.dart';
import 'invoice_screen.dart';

enum _Way { scan, gallery, manual, sale, invoice }

/// Belge ekleme: tara / galeri / elle → okuma sonucu ekranı.
Future<void> addDocument(BuildContext context, String companyId) async {
  final way = await showModalBottomSheet<_Way>(context: context, builder: (_) => const _WaySheet());
  if (way == null || !context.mounted) return;

  final scan = context.read<ScanService>();
  final ownTaxId = context.read<Ledger>().company(companyId).taxId;
  Doc doc;
  if (way == _Way.invoice) {
    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => InvoiceScreen(companyId: companyId)));
    return;
  }
  if (way == _Way.manual) {
    doc = Doc(companyId: companyId, createdAt: DateTime.now());
  } else if (way == _Way.sale) {
    doc = Doc(companyId: companyId, direction: Direction.sale, type: DocType.eArchive, payment: Payment.credit, createdAt: DateTime.now());
  } else {
    final path = way == _Way.scan ? await scan.scan() : await scan.pick();
    if (path == null || !context.mounted) return;
    final reading = _showReading(context);
    try {
      final r = await scan.read(path);
      doc = r.toDoc(companyId: companyId, imagePath: path);
      // Satıcı bizsek bu bir satış faturasıdır: karşı taraf alıcı olur.
      if (doc.partyTaxId == ownTaxId) {
        doc = doc.copyWith(
          direction: Direction.sale,
          partyTaxId: () => doc.buyerTaxId,
          buyerTaxId: () => null,
          payment: Payment.credit,
        );
      }
    } catch (_) {
      doc = Doc(
        companyId: companyId,
        imagePath: path,
        uncertain: const {'seller', 'taxId', 'date', 'number', 'total', 'lines'},
        createdAt: DateTime.now(),
      );
    } finally {
      reading.close();
    }
  }
  if (!context.mounted) return;
  await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => DocScreen(doc: doc)));
}

/// "Okunuyor" katmanı; işlem bitince kapatılır.
({void Function() close}) _showReading(BuildContext context) {
  final nav = Navigator.of(context);
  var open = true;
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (c) {
      final p = MizanPalette.of(c);
      return PopScope(
        canPop: false,
        child: Dialog(
          backgroundColor: p.card,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox.square(dimension: 32, child: CircularProgressIndicator(strokeWidth: 3, color: p.accent)),
                const SizedBox(height: 18),
                Text('Okunuyor', style: AppText.title.copyWith(color: p.ink, fontSize: 19)),
                const SizedBox(height: 4),
                Text('Karekod, tarih, tutar ve KDV aranıyor.', textAlign: TextAlign.center, style: AppText.body.copyWith(color: p.ink2)),
              ],
            ),
          ),
        ),
      );
    },
  ).then((_) => open = false);
  return (close: () {
    if (open) nav.pop();
  });
}

class _WaySheet extends StatelessWidget {
  const _WaySheet();

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    Widget row(_Way w, IconData icon, String title, String text) => InkWell(
      onTap: () => Navigator.pop(context, w),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 14, 24, 14),
        child: Row(
          children: [
            Icon(icon, color: p.accent, size: 26),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppText.row.copyWith(color: p.ink, fontWeight: FontWeight.w700)),
                  Text(text, style: AppText.reason.copyWith(color: p.muted, fontWeight: FontWeight.w500)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Belge ekle', style: AppText.title.copyWith(color: p.ink, fontSize: 19)),
          const SizedBox(height: 8),
          row(_Way.scan, Icons.document_scanner_outlined, 'Kamerayla tara', 'Kenarları bulur, düzeltir; karekodu okur'),
          row(_Way.gallery, Icons.photo_library_outlined, 'Galeriden seç', 'Daha önce çekilmiş fiş ya da fatura'),
          row(_Way.manual, Icons.edit_note_rounded, 'Elle gir', 'Fiş yanında değilse ya da okunmuyorsa'),
          row(_Way.invoice, Icons.receipt_long_outlined, 'Fatura kes', 'e-Arşiv ya da e-Fatura taslağı; PDF ve XML'),
          row(_Way.sale, Icons.north_east_rounded, 'Satış gir', 'Başka yerde kestiğin fatura ya da günlük Z raporu'),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}
