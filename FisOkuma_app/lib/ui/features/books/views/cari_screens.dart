import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/repositories/ledger.dart';
import '../../../../domain/cari.dart';
import '../../../../domain/models/move.dart';
import '../../../../domain/money.dart';
import '../../../core/format.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/fields.dart';
import '../../../core/widgets/parts.dart';
import '../../doc/views/doc_screen.dart';
import 'books_parts.dart';

/// Müşteri ve satıcı bakiyeleri (vadeli belgeler + tahsilat/ödemeler).
class CariScreen extends StatelessWidget {
  const CariScreen({super.key, required this.companyId});
  final String companyId;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final ledger = context.watch<Ledger>();
    final accounts = cariAccounts(ledger.docsOf(companyId), ledger.movesOf(companyId), ledger.company(companyId), config: ledger.posting);
    final receivable = r2(accounts.where((a) => a.balance > 0).fold(0.0, (x, a) => x + a.balance));
    final payable = r2(accounts.where((a) => a.balance < 0).fold(0.0, (x, a) => x - a.balance));
    Widget list(String title, List<CariAccount> items) => Column(
      children: [
        SectionLabel(title),
        Panel(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
          child: Column(
            children: [
              for (final a in items)
                InkWell(
                  onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => CariDetailScreen(companyId: companyId, partyKey: a.key))),
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.row.copyWith(color: p.ink)),
                              Text('${a.lines.length} hareket · son ${dotDate(a.last)}', style: AppText.reason.copyWith(color: p.muted, fontWeight: FontWeight.w500)),
                            ],
                          ),
                        ),
                        Text(tl(a.balance.abs()), style: AppText.amount.copyWith(color: a.balance == 0 ? p.muted : p.ink)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
    final customers = accounts.where((a) => a.balance > 0).toList();
    final suppliers = accounts.where((a) => a.balance < 0).toList();
    final closed = accounts.where((a) => a.balance == 0).toList();
    return Scaffold(
      body: Column(
        children: [
          TopBar(title: 'Cari hesaplar', subtitle: ledger.company(companyId).name),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                Panel(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
                  child: Column(
                    children: [
                      AmountRow('Müşterilerden alacak', receivable, color: p.ok, strong: true),
                      AmountRow('Satıcılara borç', payable, strong: true),
                    ],
                  ),
                ),
                if (accounts.isEmpty)
                  const EmptyNote(title: 'Cari hareket yok', text: 'Vadeli (veresiye) alış ve satışlar burada müşteri ve satıcı hesabına yazılır.'),
                if (customers.isNotEmpty) list('MÜŞTERİLER · ALACAK', customers),
                if (suppliers.isNotEmpty) list('SATICILAR · BORÇ', suppliers),
                if (closed.isNotEmpty) list('KAPANANLAR', closed),
                const FootNote('Yalnız "Vadeli" ödemeli belgeler cariye yazılır. Tahsilat ve ödemeler 100/102/101/121 ↔ 120/320 kaydıyla mizana girer.'),
              ],
            ),
          ),
          BottomBar(label: 'Tahsilat ya da ödeme gir', onPressed: () => showMoveSheet(context, companyId: companyId)),
        ],
      ),
    );
  }
}

/// Tek müşteri/satıcının ekstresi.
class CariDetailScreen extends StatelessWidget {
  const CariDetailScreen({super.key, required this.companyId, required this.partyKey});
  final String companyId;
  final String partyKey;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final ledger = context.watch<Ledger>();
    final a = cariAccounts(ledger.docsOf(companyId), ledger.movesOf(companyId), ledger.company(companyId), config: ledger.posting).where((x) => x.key == partyKey).firstOrNull;
    if (a == null) return const Scaffold(body: Column(children: [TopBar(title: 'Cari')]));
    var running = 0.0;
    final rows = [
      for (final l in a.lines) (l, running = r2(running + l.amount)),
    ].reversed.toList();
    return Scaffold(
      body: Column(
        children: [
          TopBar(title: a.name, subtitle: a.taxId == null ? 'Cari ekstre' : 'VKN/TCKN ${a.taxId}'),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                Panel(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(a.balance >= 0 ? 'BİZE BORCU' : 'BİZİM BORCUMUZ', style: AppText.label.copyWith(color: p.muted)),
                      const SizedBox(height: 4),
                      Text(tl(a.balance.abs()), style: AppText.big.copyWith(color: a.balance > 0 ? p.ok : p.ink)),
                    ],
                  ),
                ),
                const SectionLabel('EKSTRE'),
                Panel(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                  child: Column(
                    children: [
                      for (final (l, bal) in rows)
                        InkWell(
                          onTap: () {
                            final d = l.docId == null ? null : ledger.doc(l.docId!);
                            if (d != null) {
                              Navigator.push(context, MaterialPageRoute<void>(builder: (_) => DocScreen(doc: d)));
                            } else if (l.move != null) {
                              showMoveSheet(context, companyId: companyId, move: l.move);
                            }
                          },
                          borderRadius: BorderRadius.circular(10),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(l.text, style: AppText.row.copyWith(color: p.ink, fontSize: 15)),
                                      Text('${dotDate(l.date)} · bakiye ${tl(bal)}', style: AppText.reason.copyWith(color: p.muted, fontWeight: FontWeight.w500)),
                                    ],
                                  ),
                                ),
                                Text('${l.amount > 0 ? '+' : ''}${tl(l.amount)}', style: AppText.amount.copyWith(color: l.amount > 0 ? p.ink : p.ok)),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          BottomBar(
            label: a.balance >= 0 ? 'Tahsilat gir' : 'Ödeme gir',
            onPressed: () => showMoveSheet(
              context,
              companyId: companyId,
              kind: a.balance >= 0 ? MoveKind.collection : MoveKind.payment,
              party: (a.name, a.taxId),
              amount: a.balance.abs(),
            ),
          ),
        ],
      ),
    );
  }
}

/// Alınan ve verilen çek/senet portföyü.
class ChequesScreen extends StatelessWidget {
  const ChequesScreen({super.key, required this.companyId});
  final String companyId;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final ledger = context.watch<Ledger>();
    final papers = ledger.movesOf(companyId).where((m) => m.method.paper).toList()
      ..sort((a, b) => (a.due ?? a.date).compareTo(b.due ?? b.date));
    final today = DateTime.now();
    final open = papers.where((m) => m.status == PaperStatus.open).toList();
    final done = papers.where((m) => m.status != PaperStatus.open).toList().reversed.toList();
    double total(bool incoming) => r2(open.where((m) => m.incoming == incoming).fold(0.0, (a, m) => a + m.amount));

    Widget tile(Move m) {
      final due = m.due ?? m.date;
      final left = DateTime(due.year, due.month, due.day).difference(DateTime(today.year, today.month, today.day)).inDays;
      final tone = m.status != PaperStatus.open
          ? (m.status == PaperStatus.bounced ? p.err : p.muted)
          : (left < 0 ? p.err : (left <= 7 ? p.warn : p.muted));
      return InkWell(
        onTap: () => showMoveSheet(context, companyId: companyId, move: m),
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          child: Row(
            children: [
              LetterBadge(m.method == MoveMethod.cheque ? 'Ç' : 'S'),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(m.partyName, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.row.copyWith(color: p.ink)),
                    Text(
                      m.status == PaperStatus.open
                          ? 'Vade ${dotDate(due)} · ${left < 0 ? '${-left} gün geçti' : (left == 0 ? 'bugün' : '$left gün')}'
                          : '${m.statusLabel}${m.settledAt == null ? '' : ' · ${dotDate(m.settledAt!)}'}',
                      style: AppText.reason.copyWith(color: tone),
                    ),
                  ],
                ),
              ),
              Text('${m.incoming ? '+' : '−'}${tl(m.amount)}', style: AppText.amount.copyWith(color: m.incoming ? p.ok : p.ink)),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      body: Column(
        children: [
          TopBar(title: 'Çek ve senetler', subtitle: ledger.company(companyId).name),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                Panel(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
                  child: Column(
                    children: [
                      AmountRow('Portföyde (alınan)', total(true), color: p.ok, strong: true),
                      AmountRow('Ödenecek (verilen)', total(false), strong: true),
                    ],
                  ),
                ),
                if (papers.isEmpty)
                  const EmptyNote(title: 'Çek ya da senet yok', text: 'Tahsilat ya da ödemeyi çek/senetle girince vadesiyle burada izlenir.'),
                if (open.isNotEmpty) ...[
                  const SectionLabel('VADESİ GELECEKLER'),
                  Panel(padding: const EdgeInsets.fromLTRB(8, 4, 8, 4), child: Column(children: [for (final m in open) tile(m)])),
                ],
                if (done.isNotEmpty) ...[
                  const SectionLabel('KAPANANLAR'),
                  Panel(padding: const EdgeInsets.fromLTRB(8, 4, 8, 4), child: Column(children: [for (final m in done) tile(m)])),
                ],
                const FootNote('Alınan çek 101, alınan senet 121, verilen çek 103, verilen senet 321 hesabında izlenir; tahsil ya da ödeme bankadan (102) kapatılır.'),
              ],
            ),
          ),
          BottomBar(
            label: 'Çek ya da senet gir',
            onPressed: () => showMoveSheet(context, companyId: companyId, method: MoveMethod.cheque),
          ),
        ],
      ),
    );
  }
}

/// Tahsilat/ödeme gir ya da düzenle. Çek/senet için vade ve durum.
Future<void> showMoveSheet(
  BuildContext context, {
  required String companyId,
  Move? move,
  MoveKind kind = MoveKind.collection,
  MoveMethod method = MoveMethod.bank,
  (String, String?)? party,
  double? amount,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _MoveSheet(companyId: companyId, move: move, kind: kind, method: method, party: party, amount: amount),
);

class _MoveSheet extends StatefulWidget {
  const _MoveSheet({required this.companyId, this.move, required this.kind, required this.method, this.party, this.amount});
  final String companyId;
  final Move? move;
  final MoveKind kind;
  final MoveMethod method;
  final (String, String?)? party;
  final double? amount;

  @override
  State<_MoveSheet> createState() => _MoveSheetState();
}

class _MoveSheetState extends State<_MoveSheet> {
  late final Move? _m = widget.move;
  late MoveKind _kind = _m?.kind ?? widget.kind;
  late MoveMethod _method = _m?.method ?? widget.method;
  late final _name = TextEditingController(text: _m?.partyName ?? widget.party?.$1);
  late String? _taxId = _m?.partyTaxId ?? widget.party?.$2;
  late final _amount = TextEditingController(
    text: _m != null ? tl(_m.amount, symbol: false) : (widget.amount == null || widget.amount == 0 ? '' : tl(widget.amount!, symbol: false)),
  );
  late final _ref = TextEditingController(text: _m?.ref);
  late DateTime _date = _m?.date ?? DateTime.now();
  late DateTime _due = _m?.due ?? DateTime.now().add(const Duration(days: 30));

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _ref.dispose();
    super.dispose();
  }

  Future<void> _save({PaperStatus? status}) async {
    final amount = parseAmount(_amount.text);
    if (_name.text.trim().isEmpty || amount == null || amount <= 0) return;
    final ledger = context.read<Ledger>();
    final known = cariAccounts(ledger.docsOf(widget.companyId), const [], ledger.company(widget.companyId))
        .where((a) => a.name.toLowerCase() == _name.text.trim().toLowerCase())
        .firstOrNull;
    await ledger.saveMove(Move(
      id: _m?.id,
      companyId: widget.companyId,
      kind: _kind,
      method: _method,
      partyName: _name.text.trim(),
      partyTaxId: _taxId ?? known?.taxId,
      date: _date,
      amount: amount,
      due: _method.paper ? _due : null,
      ref: _ref.text.trim(),
      status: status ?? _m?.status ?? (_method.paper ? PaperStatus.open : PaperStatus.settled),
      settledAt: status == null ? _m?.settledAt : (status == PaperStatus.open ? null : DateTime.now()),
    ));
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final ledger = context.read<Ledger>();
    final names = {
      for (final a in cariAccounts(ledger.docsOf(widget.companyId), ledger.movesOf(widget.companyId), ledger.company(widget.companyId))) a.name: a.taxId,
    };
    final open = _m != null && _m.method.paper && _m.status == PaperStatus.open;
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, MediaQuery.viewInsetsOf(context).bottom + 16),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(_m == null ? 'Tahsilat / ödeme' : '${_m.kind.label} · ${_m.statusLabel}', textAlign: TextAlign.center, style: AppText.title.copyWith(color: p.ink, fontSize: 19)),
            const SizedBox(height: 10),
            SegmentedButton<MoveKind>(
              segments: [for (final k in MoveKind.values) ButtonSegment(value: k, label: Text(k.label))],
              selected: {_kind},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => _kind = s.first),
            ),
            LabeledField(
              label: _kind == MoveKind.collection ? 'MÜŞTERİ' : 'SATICI',
              controller: _name,
              onChanged: (v) => setState(() => _taxId = names[v.trim()]),
            ),
            if (names.isNotEmpty && _name.text.isEmpty)
              Wrap(
                spacing: 6,
                children: [
                  for (final n in names.keys.take(6))
                    ActionChip(label: Text(n), onPressed: () => setState(() {
                      _name.text = n;
                      _taxId = names[n];
                    })),
                ],
              ),
            LabeledField(
              label: 'TUTAR',
              controller: _amount,
              hint: '0,00',
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                for (final m in MoveMethod.values)
                  ChoiceChip(label: Text(m.label), selected: _method == m, onSelected: (_) => setState(() => _method = m)),
              ],
            ),
            TextButton(
              onPressed: () async {
                final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2020), lastDate: DateTime.now());
                if (d != null) setState(() => _date = d);
              },
              child: Text('İşlem tarihi ${dotDate(_date)}'),
            ),
            if (_method.paper) ...[
              LabeledField(label: _method == MoveMethod.cheque ? 'ÇEK NO / BANKA' : 'SENET NO', controller: _ref),
              TextButton(
                onPressed: () async {
                  final d = await showDatePicker(context: context, initialDate: _due, firstDate: DateTime(2020), lastDate: DateTime(DateTime.now().year + 3));
                  if (d != null) setState(() => _due = d);
                },
                child: Text('Vade ${dotDate(_due)}'),
              ),
            ],
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _save,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), backgroundColor: p.accent),
              child: Text('Kaydet', style: AppText.button.copyWith(fontSize: 16)),
            ),
            if (open)
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => _save(status: PaperStatus.settled),
                      child: Text(_m.incoming ? 'Tahsil edildi' : 'Ödendi'),
                    ),
                  ),
                  if (_m.incoming)
                    Expanded(
                      child: TextButton(
                        onPressed: () => _save(status: PaperStatus.bounced),
                        style: TextButton.styleFrom(foregroundColor: p.err),
                        child: const Text('Karşılıksız çıktı'),
                      ),
                    ),
                ],
              ),
            if (_m != null && _m.method.paper && _m.status != PaperStatus.open)
              TextButton(onPressed: () => _save(status: PaperStatus.open), child: const Text('Portföye geri al')),
            if (_m != null)
              TextButton(
                onPressed: () async {
                  await context.read<Ledger>().deleteMove(_m);
                  if (context.mounted) Navigator.pop(context);
                },
                style: TextButton.styleFrom(foregroundColor: p.err),
                child: const Text('Sil'),
              ),
          ],
        ),
      ),
    );
  }
}
