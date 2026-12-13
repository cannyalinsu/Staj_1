import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/repositories/ledger.dart';
import '../../../../data/services/api_store.dart' show DocRequest;
import '../../../../domain/models/document.dart';
import '../../../../domain/money.dart';
import '../../../core/format.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/doc_list.dart';
import '../../../core/widgets/parts.dart';
import '../../books/views/books_screen.dart';
import '../../doc/views/add_doc_flow.dart';
import '../../doc/views/doc_screen.dart';
import '../../settings/views/settings_sheet.dart';
import '../view_models/client_home_view_model.dart';
import 'requests_screen.dart';

/// Mükellefin ana ekranı.
class ClientHomeScreen extends StatefulWidget {
  const ClientHomeScreen({super.key, required this.companyId});
  final String companyId;

  @override
  State<ClientHomeScreen> createState() => _ClientHomeScreenState();
}

class _ClientHomeScreenState extends State<ClientHomeScreen> {
  late final _vm = ClientHomeViewModel(context.read<Ledger>(), widget.companyId);

  /// Müşavirin istediği belgeler (yalnız sunucuda); yüklenemezse kart görünmez.
  late Future<List<DocRequest>> _requests = _loadRequests();

  Future<List<DocRequest>> _loadRequests() => context.read<Ledger>().requests(widget.companyId).catchError((Object _) => <DocRequest>[]);

  Future<void> _openRequests() async {
    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => RequestsScreen(companyId: widget.companyId)));
    if (!mounted) return;
    final next = _loadRequests();
    setState(() {
      _requests = next;
    });
  }

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  void _open(Doc d) => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => DocScreen(doc: d)));

  Future<void> _send({bool all = false}) async {
    final n = await _vm.send(allDrafts: all);
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$n belge müşavire gönderildi')));
  }

  Reason _reason(Doc d, MizanPalette p) => switch (d.status) {
    DocStatus.draft => ('Taslak · gönderilmedi', p.warn),
    DocStatus.sent => ('Müşavirde', p.muted),
    DocStatus.approved => ('Onaylandı', p.ok),
    DocStatus.exported => ('Kayda aktarıldı', p.ok),
    DocStatus.question => (d.note ?? 'Soru var', p.warn),
    DocStatus.rejected => (d.note ?? 'Reddedildi', p.err),
  };

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        final now = DateTime.now();
        final m = _vm.month(now);
        final docs = _vm.docs;
        final returned = _vm.returned;
        final drafts = _vm.draftIds.length;
        return PopScope(
          canPop: !_vm.selecting,
          onPopInvokedWithResult: (popped, _) {
            if (!popped) _vm.clear();
          },
          child: Scaffold(
            body: Column(
              children: [
                TopBar(
                  title: _vm.company.name,
                  back: false,
                  leading: IconButton(
                    tooltip: 'Ayarlar',
                    onPressed: () => showSettings(context),
                    icon: Icon(Icons.tune_rounded, color: p.ink),
                  ),
                  trailing: IconButton(
                    tooltip: 'Defter ve beyanlar',
                    onPressed: () =>
                        Navigator.push(context, MaterialPageRoute<void>(builder: (_) => BooksScreen(companyId: widget.companyId))),
                    icon: Icon(Icons.menu_book_rounded, color: p.ink),
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 16),
                    children: [
                      _MonthCard(
                        title: '${upTr(monthName(now.month))} GİDERİ',
                        total: m.total,
                        vat: m.vat,
                        sales: m.sales,
                        count: m.count,
                        parts: [
                          if (m.drafts > 0) ('${m.drafts} taslak', p.warn),
                          if (m.waiting > 0) ('${m.waiting} müşavirde', p.muted),
                          if (m.approved > 0) ('${m.approved} onaylı', p.ok),
                        ],
                      ),
                      FutureBuilder<List<DocRequest>>(
                        future: _requests,
                        builder: (context, s) {
                          final open = [
                            for (final r in s.data ?? const <DocRequest>[])
                              if (r.open) r,
                          ];
                          if (open.isEmpty) return const SizedBox.shrink();
                          return Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: _RequestsCard(requests: open, onTap: _openRequests),
                          );
                        },
                      ),
                      if (returned.isNotEmpty) ...[
                        const SectionLabel('MÜŞAVİRDEN DÖNENLER'),
                        Panel(
                          padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                          child: Column(
                            children: [for (final d in returned) DocTile(doc: d, reason: _reason(d, p), onTap: () => _open(d))],
                          ),
                        ),
                      ],
                      if (_vm.selecting)
                        Padding(
                          padding: const EdgeInsets.only(top: 14),
                          child: SelectionHeader(count: _vm.selected.length, onClear: _vm.clear),
                        )
                      else
                        SectionLabel(
                          'BELGELER',
                          action: drafts > 1 ? 'taslakları gönder ($drafts)' : null,
                          onAction: () => _send(all: true),
                        ),
                      if (docs.isEmpty)
                        const EmptyNote(
                          title: 'Henüz belge yok',
                          text: 'Fiş ya da faturanı tara. Karekodlu e-belgeler tek dokunuşla okunur.',
                        )
                      else
                        DocGroups(
                          docs: docs,
                          selected: _vm.selected,
                          reason: (d) => _reason(d, p),
                          onTap: (d) => _vm.selecting && _vm.canSelect(d) ? _vm.toggle(d) : _open(d),
                          onLongPress: _vm.toggle,
                        ),
                    ],
                  ),
                ),
                if (_vm.selecting)
                  BottomBar(label: 'Seçilenleri gönder (${_vm.selected.length})', onPressed: _send)
                else
                  BottomBar(label: 'Belge ekle', onPressed: () => addDocument(context, widget.companyId)),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _MonthCard extends StatelessWidget {
  const _MonthCard({
    required this.title,
    required this.total,
    required this.vat,
    required this.sales,
    required this.count,
    required this.parts,
  });
  final String title;
  final double total;
  final double vat;
  final double sales;
  final int count;
  final List<(String, Color)> parts;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    return Panel(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppText.label.copyWith(color: p.muted)),
          const SizedBox(height: 4),
          Text(tl(total), style: AppText.big.copyWith(color: p.ink)),
          Text('İndirilecek KDV ${tl(vat)} · $count belge', style: AppText.body.copyWith(color: p.ink2, fontSize: 14)),
          if (sales > 0) Text('Satış ${tl(sales)}', style: AppText.body.copyWith(color: p.ok, fontSize: 14)),
          if (parts.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Container(height: 1, color: p.line),
            ),
            Wrap(
              spacing: 16,
              children: [for (final (t, c) in parts) Text(t, style: AppText.reason.copyWith(color: c))],
            ),
          ],
        ],
      ),
    );
  }
}

/// Müşavirin istediği, yanıt bekleyen belgeler: ilk ikisinin adı ve sayı.
class _RequestsCard extends StatelessWidget {
  const _RequestsCard({required this.requests, required this.onTap});
  final List<DocRequest> requests;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final names = requests.take(2).map((r) => r.title).join(', ');
    final more = requests.length > 2 ? ' ve ${requests.length - 2} belge daha' : '';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Material(
        color: p.warnSoft,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 12, 14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        requests.length == 1 ? 'MÜŞAVİRİN BİR BELGE İSTİYOR' : 'MÜŞAVİRİN ${requests.length} BELGE İSTİYOR',
                        style: AppText.label.copyWith(color: p.warn),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$names$more',
                        style: AppText.body.copyWith(color: p.ink, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: p.ink2),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
