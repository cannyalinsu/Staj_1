import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/repositories/ledger.dart';
import '../../../../data/services/api_store.dart' show DocRequest, RequestState;
import '../../../../domain/models/document.dart';
import '../../../core/format.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/doc_list.dart';
import '../../../core/widgets/parts.dart';
import '../../doc/views/add_doc_flow.dart';

/// Müşavirin bu firmadan istediği eksik belgeler. Açık istek bir belgeyle ya da notla ("bu belge yok") yanıtlanır;
/// kapatma ve yeniden isteme müşavirde (web).
class RequestsScreen extends StatefulWidget {
  const RequestsScreen({super.key, required this.companyId});
  final String companyId;

  @override
  State<RequestsScreen> createState() => _RequestsScreenState();
}

class _RequestsScreenState extends State<RequestsScreen> {
  late Future<List<DocRequest>> _requests = context.read<Ledger>().requests(widget.companyId);

  void _reload() {
    final next = context.read<Ledger>().requests(widget.companyId);
    setState(() {
      _requests = next;
    });
  }

  Future<void> _answer(DocRequest r) async {
    final result = await showModalBottomSheet<_SheetResult>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _AnswerSheet(request: r),
    );
    if (!mounted) return;
    switch (result) {
      case _SheetResult.sent:
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Yanıtın müşavire gitti.')));
      case _SheetResult.add:
        // Belge eklenip sunucuya gidince yeniden yanıtlanır (sıradaki belge listede görünmez).
        await addDocument(context, widget.companyId);
        if (!mounted) return;
      case null:
        break;
    }
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    return Scaffold(
      body: Column(
        children: [
          const TopBar(title: 'İstenen belgeler', subtitle: 'Müşavirin eksik gördüğü belgeler. Belgeyle ya da notla yanıtla.'),
          Expanded(
            child: FutureBuilder<List<DocRequest>>(
              future: _requests,
              builder: (context, s) {
                if (s.hasError) {
                  return const EmptyNote(title: 'İstekler yüklenemedi', text: 'İnternet bağlantını kontrol edip tekrar dene.');
                }
                final list = s.data;
                if (list == null) return Center(child: CircularProgressIndicator(color: p.accent));
                final open = [
                  for (final r in list)
                    if (r.open) r,
                ];
                final rest = [
                  for (final r in list)
                    if (!r.open) r,
                ];
                return RefreshIndicator(
                  onRefresh: () async {
                    _reload();
                    await _requests;
                  },
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 24),
                    children: [
                      if (list.isEmpty) const EmptyNote(title: 'İstek yok', text: 'Müşavirin bir belge isterse burada görünür.'),
                      if (open.isNotEmpty) ...[
                        SectionLabel('BEKLEYEN (${open.length})'),
                        for (final r in open) _RequestCard(request: r, onAnswer: () => _answer(r)),
                      ],
                      if (rest.isNotEmpty) ...[const SectionLabel('YANITLANAN VE KAPANAN'), for (final r in rest) _RequestCard(request: r)],
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({required this.request, this.onAnswer});
  final DocRequest request;
  final VoidCallback? onAnswer;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final r = request;
    final today = DateUtils.dateOnly(DateTime.now());
    final late = r.open && r.due != null && r.due!.isBefore(today);
    final (status, color) = switch (r.state) {
      RequestState.open => (r.due == null ? 'Yanıt bekleniyor' : 'Son gün ${dotDate(r.due!)}', late ? p.err : p.warn),
      RequestState.answered => ('Yanıtın müşavirde', p.muted),
      RequestState.closed => (r.cancelled ? 'Müşavir vazgeçti' : 'Tamamlandı', r.cancelled ? p.muted : p.ok),
    };
    final ledger = context.read<Ledger>();
    final doc = r.documentId == null ? null : ledger.docsOf(r.companyId).where((d) => d.id == r.documentId).firstOrNull;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              r.title,
              style: AppText.row.copyWith(color: p.ink, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            Text(status, style: AppText.reason.copyWith(color: color)),
            if (r.note case final note?) ...[const SizedBox(height: 6), Text(note, style: AppText.body.copyWith(color: p.ink2))],
            if (!r.open && (doc != null || r.reply != null)) ...[
              const SizedBox(height: 8),
              Container(height: 1, color: p.line),
              const SizedBox(height: 8),
              if (doc != null) Text('Belge: ${doc.title}', style: AppText.body.copyWith(color: p.ink2)),
              if (r.documentId != null && doc == null) Text('Belge eklendi', style: AppText.body.copyWith(color: p.ink2)),
              if (r.reply case final reply?) Text('Notun: $reply', style: AppText.body.copyWith(color: p.ink2)),
            ],
            if (onAnswer != null) ...[
              const SizedBox(height: 10),
              FilledButton(
                onPressed: onAnswer,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  backgroundColor: p.accent,
                  foregroundColor: p.onAccent,
                ),
                child: const Text('Yanıtla'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

enum _SheetResult { sent, add }

/// Yanıt: firmanın sunucudaki belgelerinden biri ve/veya not. Belge yoksa önce eklenir, sonra buradan seçilir.
class _AnswerSheet extends StatefulWidget {
  const _AnswerSheet({required this.request});
  final DocRequest request;

  @override
  State<_AnswerSheet> createState() => _AnswerSheetState();
}

class _AnswerSheetState extends State<_AnswerSheet> {
  static const _shown = 30;
  static const _replyMax = 1000;
  final _reply = TextEditingController();
  String? _docId;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _reply.text.trim();
    if (_docId == null && text.isEmpty) {
      setState(() => _error = 'Bir belge seç ya da not yaz.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await context.read<Ledger>().answerRequest(widget.request, documentId: _docId, reply: text.isEmpty ? null : text);
    if (!mounted) return;
    if (err == null) {
      Navigator.pop(context, _SheetResult.sent);
    } else {
      setState(() {
        _busy = false;
        _error = err;
      });
    }
  }

  Reason _reason(Doc d, MizanPalette p) => (
    d.status == DocStatus.draft
        ? 'Taslak · ${d.date == null ? 'tarihsiz' : dotDate(d.date!)}'
        : (d.date == null ? 'Tarihsiz' : dotDate(d.date!)),
    d.status == DocStatus.draft ? p.warn : p.muted,
  );

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final docs = context.read<Ledger>().answerableDocs(widget.request.companyId).take(_shown).toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            children: [
              Text(widget.request.title, style: AppText.title.copyWith(color: p.ink)),
              const SizedBox(height: 4),
              Text('Belgeyi seç ya da neden olmadığını yaz.', style: AppText.body.copyWith(color: p.muted)),
              const SizedBox(height: 14),
              Text('BELGE', style: AppText.label.copyWith(color: p.muted)),
              if (docs.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text('Bu firmada gönderilmiş belge yok. Önce belgeyi ekle.', style: AppText.body.copyWith(color: p.ink2)),
                )
              else
                for (final d in docs)
                  DocTile(
                    doc: d,
                    reason: _reason(d, p),
                    selected: d.id == _docId,
                    onTap: () => setState(() => _docId = _docId == d.id ? null : d.id),
                  ),
              TextButton.icon(
                onPressed: _busy ? null : () => Navigator.pop(context, _SheetResult.add),
                style: TextButton.styleFrom(foregroundColor: p.accent, minimumSize: const Size.fromHeight(44)),
                icon: const Icon(Icons.add_a_photo_outlined),
                label: const Text('Yeni belge ekle (sonra burada seç)'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _reply,
                maxLength: _replyMax,
                minLines: 2,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Not (isteğe bağlı)', hintText: 'Örn. Bu ay kira ödenmedi, fatura yok.'),
              ),
              if (_error case final e?)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(e, style: AppText.reason.copyWith(color: p.err)),
                ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _busy ? null : _send,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  backgroundColor: p.accent,
                  foregroundColor: p.onAccent,
                ),
                child: Text(_busy ? 'Gönderiliyor…' : 'Yanıtı gönder'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
