import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/repositories/ledger.dart';
import '../../../../domain/models/asset.dart';
import '../../../../domain/money.dart';
import '../../../core/format.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/fields.dart';
import '../../../core/widgets/parts.dart';
import 'books_parts.dart';

/// Demirbaş kartları ve amortisman.
class AssetsScreen extends StatelessWidget {
  const AssetsScreen({super.key, required this.companyId});
  final String companyId;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final ledger = context.watch<Ledger>();
    final assets = ledger.assetsOf(companyId);
    final year = DateTime.now().year;
    final thisYear = assets.fold(0.0, (a, x) => a + x.schedule().where((s) => s.$1 == year).fold(0.0, (b, s) => b + s.$2));
    return Scaffold(
      body: Column(
        children: [
          TopBar(title: 'Demirbaşlar', subtitle: ledger.company(companyId).name),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                Panel(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('$year AMORTİSMANI', style: AppText.label.copyWith(color: p.muted)),
                      const SizedBox(height: 4),
                      Text(tl(r2(thisYear)), style: AppText.big.copyWith(color: p.ink)),
                      Text('Yıl sonunda 770 / 257 kaydıyla mizana girer', style: AppText.body.copyWith(color: p.ink2, fontSize: 14)),
                    ],
                  ),
                ),
                const SectionLabel('KARTLAR'),
                if (assets.isEmpty)
                  const EmptyNote(title: 'Demirbaş yok', text: 'Sınırın üstündeki demirbaş faturalarından ya da elle kart aç.')
                else
                  Panel(
                    padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                    child: Column(
                      children: [
                        for (final a in assets)
                          InkWell(
                            onTap: () => showAssetSheet(context, companyId: companyId, asset: a),
                            borderRadius: BorderRadius.circular(10),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(a.name, style: AppText.row.copyWith(color: p.ink)),
                                        Text(
                                          '${dotDate(a.date)} · ${a.life} yıl · %${(a.rate * 100).toStringAsFixed(a.rate * 100 % 1 == 0 ? 0 : 2)} ${a.method.label.toLowerCase()}',
                                          style: AppText.reason.copyWith(color: p.muted, fontWeight: FontWeight.w500),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(tl(r2(a.cost - a.accumulated(year))), style: AppText.amount.copyWith(color: p.ink)),
                                      Text('maliyet ${tl(a.cost)}', style: AppText.reason.copyWith(color: p.muted, fontWeight: FontWeight.w500)),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                const FootNote('Sağdaki tutar bu yıl sonundaki net değerdir. Faydalı ömürler VUK amortisman listesinden; müşavir değiştirebilir.'),
              ],
            ),
          ),
          BottomBar(label: 'Demirbaş kartı aç', onPressed: () => showAssetSheet(context, companyId: companyId)),
        ],
      ),
    );
  }
}

/// Demirbaş ekle / düzenle. [draft] bir faturadan önerilen değerler.
Future<void> showAssetSheet(BuildContext context, {required String companyId, Asset? asset, Asset? draft}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _AssetSheet(companyId: companyId, asset: asset, draft: draft),
    );

class _AssetSheet extends StatefulWidget {
  const _AssetSheet({required this.companyId, this.asset, this.draft});
  final String companyId;
  final Asset? asset;
  final Asset? draft;

  @override
  State<_AssetSheet> createState() => _AssetSheetState();
}

class _AssetSheetState extends State<_AssetSheet> {
  late final Asset? _start = widget.asset ?? widget.draft;
  late final _name = TextEditingController(text: _start?.name);
  late final _cost = TextEditingController(text: _start == null ? '' : tl(_start.cost, symbol: false));
  late int _life = _start?.life ?? 5;
  late DepMethod _method = _start?.method ?? DepMethod.straight;
  late DateTime _date = _start?.date ?? DateTime.now();

  @override
  void dispose() {
    _name.dispose();
    _cost.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final cost = parseAmount(_cost.text);
    if (_name.text.trim().isEmpty || cost == null || cost <= 0) return;
    await context.read<Ledger>().saveAsset(Asset(
      id: widget.asset?.id,
      companyId: widget.companyId,
      name: _name.text.trim(),
      cost: cost,
      date: _date,
      life: _life,
      method: _method,
      docId: _start?.docId,
    ));
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final cost = parseAmount(_cost.text);
    final preview = cost == null ? null : Asset(companyId: '', name: '', cost: cost, date: _date, life: _life, method: _method).schedule();
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, MediaQuery.viewInsetsOf(context).bottom + 16),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.asset == null ? 'Demirbaş kartı' : widget.asset!.name, textAlign: TextAlign.center, style: AppText.title.copyWith(color: p.ink, fontSize: 19)),
            LabeledField(label: 'ADI', controller: _name, hint: 'Örn. Dizüstü bilgisayar', onChanged: (_) => setState(() {})),
            LabeledField(
              label: 'MALİYET (KDV HARİÇ)',
              controller: _cost,
              hint: '0,00',
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 6),
            Text('FAYDALI ÖMÜR', style: AppText.label.copyWith(color: p.muted)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (label, life) in assetPresets)
                  ChoiceChip(
                    label: Text('$label · $life yıl'),
                    selected: _life == life,
                    onSelected: (_) => setState(() => _life = life),
                  ),
              ],
            ),
            Row(
              children: [
                Text('$_life yıl', style: AppText.row.copyWith(color: p.ink)),
                Expanded(
                  child: Slider(
                    value: _life.toDouble(),
                    min: 2,
                    max: 50,
                    divisions: 48,
                    onChanged: (v) => setState(() => _life = v.round()),
                  ),
                ),
              ],
            ),
            SegmentedButton<DepMethod>(
              segments: [for (final m in DepMethod.values) ButtonSegment(value: m, label: Text(m.label))],
              selected: {_method},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => _method = s.first),
            ),
            TextButton(
              onPressed: () async {
                final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2000), lastDate: DateTime.now());
                if (d != null) setState(() => _date = d);
              },
              child: Text('Alış tarihi ${dotDate(_date)}'),
            ),
            if (preview != null && preview.isNotEmpty) ...[
              Text('AMORTİSMAN PLANI', style: AppText.label.copyWith(color: p.muted)),
              for (final (y, amount) in preview.take(6)) AmountRow('$y', amount),
              if (preview.length > 6) Text('… ${preview.length - 6} yıl daha', style: AppText.reason.copyWith(color: p.muted)),
            ],
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _save,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), backgroundColor: p.accent),
              child: Text('Kaydet', style: AppText.button.copyWith(fontSize: 16)),
            ),
            if (widget.asset != null)
              TextButton(
                onPressed: () async {
                  await context.read<Ledger>().deleteAsset(widget.asset!);
                  if (context.mounted) Navigator.pop(context);
                },
                style: TextButton.styleFrom(foregroundColor: p.err),
                child: const Text('Kartı sil'),
              ),
          ],
        ),
      ),
    );
  }
}
