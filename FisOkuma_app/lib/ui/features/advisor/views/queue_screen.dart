import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/repositories/ledger.dart';
import '../../../../domain/money.dart';
import '../../../core/format.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/doc_list.dart';
import '../../../core/widgets/parts.dart';
import '../../doc/views/doc_screen.dart';
import '../../books/views/books_screen.dart';
import '../../start/views/company_form_screen.dart';
import '../../start/views/invite_sheets.dart';
import '../view_models/queue_view_model.dart';
import 'export_screen.dart';
import 'team_screen.dart';

/// Müşavirin bir mükellef için kontrol kuyruğu.
class QueueScreen extends StatefulWidget {
  const QueueScreen({super.key, required this.companyId});
  final String companyId;

  @override
  State<QueueScreen> createState() => _QueueScreenState();
}

class _QueueScreenState extends State<QueueScreen> {
  late final _vm = QueueViewModel(context.read<Ledger>(), widget.companyId);

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  void _push(Widget w) => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => w));

  Future<void> _approve() async {
    final n = await _vm.approveSelected();
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$n belge onaylandı')));
  }

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        final queue = _vm.queue;
        final ready = _vm.readyIds.length;
        return PopScope(
          canPop: !_vm.selecting,
          onPopInvokedWithResult: (popped, _) {
            if (!popped) _vm.clear();
          },
          child: Scaffold(
            body: Column(
              children: [
                TopBar(
                  title: 'Kontrol kuyruğu',
                  subtitle: '${_vm.company.name} · ${monthYear(DateTime.now())}\nOkuması şüpheli belgeleri onaylamadan önce gözden geçir.',
                  trailing: PopupMenuButton<int>(
                    tooltip: 'Daha fazla',
                    icon: Icon(Icons.more_vert_rounded, color: p.ink),
                    color: p.card,
                    onSelected: (v) => switch (v) {
                      0 => _push(BooksScreen(companyId: widget.companyId)),
                      1 => _push(ExportScreen(companyId: widget.companyId)),
                      2 => showInvite(context, widget.companyId, InviteRole.member),
                      4 => showCompanyStaff(context, widget.companyId),
                      _ => _push(CompanyFormScreen(company: _vm.company)),
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(value: 0, child: Text('Defter ve beyanlar')),
                      const PopupMenuItem(value: 1, child: Text('Onaylılar ve aktarım')),
                      if (context.read<Ledger>().cloud) const PopupMenuItem(value: 2, child: Text('Mükellefi davet et')),
                      if (context.read<Ledger>().isOfficeOwner(widget.companyId)) const PopupMenuItem(value: 4, child: Text('Çalışan ata')),
                      const PopupMenuItem(value: 3, child: Text('Firma bilgisi')),
                    ],
                  ),
                ),
                if (_vm.selecting)
                  SelectionHeader(count: _vm.selected.length, onClear: _vm.clear)
                else if (queue.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(28, 0, 16, 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text('${queue.length} BELGE', style: AppText.label.copyWith(color: p.muted, fontSize: 13)),
                        ),
                        if (ready > 0)
                          TextButton(
                            onPressed: _vm.selectReady,
                            style: TextButton.styleFrom(foregroundColor: p.accent),
                            child: Text('sorunsuzları seç ($ready)', style: AppText.body),
                          ),
                      ],
                    ),
                  ),
                Expanded(
                  child: queue.isEmpty
                      ? const EmptyNote(
                          title: 'Kuyruk boş',
                          text: 'Mükellefin gönderdiği belgeler burada sıraya girer. Onaylananlar aktarıma hazır.',
                        )
                      : ListView(
                          padding: const EdgeInsets.only(top: 4, bottom: 8),
                          children: [
                            DocGroups(
                              docs: queue,
                              selected: _vm.selected,
                              reason: (d) {
                                final (level, text) = _vm.reason(d);
                                return (text, levelColor(level, p));
                              },
                              onTap: (d) => _vm.selecting ? _vm.toggle(d) : _push(DocScreen(doc: d)),
                              onLongPress: _vm.toggle,
                            ),
                          ],
                        ),
                ),
                if (_vm.selecting)
                  BottomBar(
                    label: 'Seçilenleri onayla (${_vm.selected.length})',
                    onPressed: _approve,
                    top: Row(
                      children: [
                        Expanded(
                          child: Text('Seçilen toplam', style: AppText.body.copyWith(color: p.ink2)),
                        ),
                        Text(tl(_vm.selectedTotal), style: AppText.amount.copyWith(color: p.ink)),
                      ],
                    ),
                  )
                else if (queue.isEmpty)
                  BottomBar(
                    label: 'Aktarıma geç',
                    onPressed: () => _push(ExportScreen(companyId: widget.companyId)),
                  )
                else
                  BottomBar(
                    label: 'İlk belgeden başla',
                    onPressed: () => _push(DocScreen(doc: queue.first)),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
