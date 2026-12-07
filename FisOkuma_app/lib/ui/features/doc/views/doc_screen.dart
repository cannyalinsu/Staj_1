import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/repositories/ledger.dart';
import '../../../../domain/checks.dart';
import '../../../../domain/models/document.dart';
import '../../../../domain/money.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/fields.dart';
import '../../../core/widgets/parts.dart';
import '../view_models/doc_view_model.dart';
import '../../books/views/assets_screen.dart';
import 'doc_parts.dart';
import 'invoice_screen.dart';
import 'vat_line_sheet.dart';

/// Okuma sonucu (mükellef) ve kontrol/onay (müşavir) ekranı.
class DocScreen extends StatefulWidget {
  const DocScreen({super.key, required this.doc});
  final Doc doc;

  @override
  State<DocScreen> createState() => _DocScreenState();
}

class _DocScreenState extends State<DocScreen> {
  late final _vm = DocViewModel(context.read<Ledger>(), widget.doc);
  late final _seller = TextEditingController(text: widget.doc.partyName);
  late final _taxId = TextEditingController(text: widget.doc.partyTaxId);
  late final _number = TextEditingController(text: widget.doc.number);
  late final _zNo = TextEditingController(text: widget.doc.zNo);
  late final _total = TextEditingController(text: widget.doc.total == null ? '' : tl(widget.doc.total!, symbol: false));

  @override
  void dispose() {
    for (final c in [_seller, _taxId, _number, _zNo, _total]) {
      c.dispose();
    }
    _vm.dispose();
    super.dispose();
  }

  String? Function() _opt(String v) => () => v.trim().isEmpty ? null : v.trim();

  Future<void> _done(DocStatus status, String message, {String? Function()? note}) async {
    await _vm.save(status: status, note: note);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    Navigator.pop(context);
  }

  Future<void> _ask({required bool reject}) async {
    final text = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => NoteSheet(reject: reject),
    );
    if (text == null) return;
    await _done(
      reject ? DocStatus.rejected : DocStatus.question,
      reject ? 'Belge reddedildi' : 'Soru mükellefe iletildi',
      note: () => text,
    );
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _vm.doc.date ?? now,
      firstDate: DateTime(now.year - 6),
      lastDate: DateTime(now.year + 1),
    );
    if (d != null) _vm.update((x) => x.copyWith(date: () => d), field: 'date');
  }

  Future<void> _editLine(int? index) async {
    final r = await showModalBottomSheet<(bool, VatLine?)>(
      context: context,
      isScrollControlled: true,
      builder: (_) => VatLineSheet(line: index == null ? null : _vm.doc.lines[index]),
    );
    if (r != null) _vm.setLine(index, r.$2);
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Belge silinsin mi?'),
        content: const Text('Bu işlem geri alınamaz.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Sil')),
        ],
      ),
    );
    if (ok != true) return;
    await _vm.delete();
    if (mounted) Navigator.pop(context);
  }

  Future<void> _confirmLeave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Değişiklikler kaydedilmedi'),
        content: const Text('Çıkarsan bu belgedeki düzeltmeler kaybolur.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Kal')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Çık')),
        ],
      ),
    );
    if (leave == true && mounted) {
      _vm.dirty = false;
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        final p = MizanPalette.of(context);
        final d = _vm.doc;
        final advisor = _vm.role == Role.advisor;
        final edit = _vm.editable;
        final unsure = d.uncertain;
        return PopScope(
          canPop: !edit || !(_vm.dirty || _vm.isNew),
          onPopInvokedWithResult: (popped, _) {
            if (!popped) _confirmLeave();
          },
          child: Scaffold(
            body: Column(
              children: [
                TopBar(
                  title: d.type.label,
                  subtitle: _vm.isNew
                      ? '${d.source.label}. Sarı alanları belgeyle karşılaştır.'
                      : context.read<Ledger>().queued(d.id!)
                          ? '${d.source.label} · Sırada: bağlantı gelince gönderilir'
                          : '${d.source.label} · ${d.status.label}',
                  trailing: _vm.isNew || !edit || advisor
                      ? null
                      : IconButton(tooltip: 'Sil', onPressed: _delete, icon: Icon(Icons.delete_outline_rounded, color: p.ink)),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 20),
                    children: [
                      if (d.note != null && (d.status == DocStatus.question || d.status == DocStatus.rejected))
                        AdvisorNote(text: d.note!, rejected: d.status == DocStatus.rejected),
                      if (d.imagePath != null || d.hasImage) DocThumb(doc: d),
                      if (d.issued) IssuedInvoice(doc: d, editable: edit && !_vm.isNew),
                      const SectionLabel('KONTROL'),
                      IssueList(
                        issues: _vm.issues,
                        duplicate: _vm.duplicate,
                        onDuplicate: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(builder: (_) => DocScreen(doc: _vm.duplicate!)),
                        ),
                      ),
                      SectionLabel(d.isSale ? 'SATIŞ BELGESİ' : 'BELGE'),
                      if (edit)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                          child: ChoiceChips<DocType>(
                            values: d.isSale
                                ? const [DocType.eArchive, DocType.eInvoice, DocType.invoice, DocType.freelance, DocType.receipt]
                                : DocType.values,
                            value: d.type,
                            label: (t) => d.isSale && t == DocType.receipt ? 'Z raporu' : t.label,
                            onChanged: (t) => _vm.update((x) => x.copyWith(type: t)),
                          ),
                        ),
                      Panel(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
                        child: Column(
                          children: [
                            LabeledField(
                              label: d.isSale ? 'MÜŞTERİ' : 'SATICI',
                              controller: _seller,
                              enabled: edit,
                              hint: 'Ünvan',
                              warn: unsure.contains('seller'),
                              onChanged: (v) => _vm.update((x) => x.copyWith(partyName: _opt(v)), field: 'seller'),
                            ),
                            LabeledField(
                              label: d.isSale ? 'MÜŞTERİ VERGİ NO' : 'SATICI VERGİ NO',
                              controller: _taxId,
                              enabled: edit,
                              keyboardType: TextInputType.number,
                              formatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(11)],
                              warn: unsure.contains('taxId'),
                              onChanged: (v) => _vm.update((x) => x.copyWith(partyTaxId: _opt(v)), field: 'taxId'),
                            ),
                            DateRow(date: d.date, warn: unsure.contains('date'), onTap: edit ? _pickDate : null),
                            Row(
                              children: [
                                Expanded(
                                  child: LabeledField(
                                    label: d.type.isInvoice ? 'FATURA NO' : 'BELGE NO',
                                    controller: _number,
                                    enabled: edit,
                                    warn: unsure.contains('number'),
                                    onChanged: (v) => _vm.update((x) => x.copyWith(number: _opt(v)), field: 'number'),
                                  ),
                                ),
                                if (d.type == DocType.receipt) ...[
                                  const SizedBox(width: 20),
                                  Expanded(
                                    child: LabeledField(
                                      label: 'Z NO',
                                      controller: _zNo,
                                      enabled: edit,
                                      keyboardType: TextInputType.number,
                                      onChanged: (v) => _vm.update((x) => x.copyWith(zNo: _opt(v))),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            LabeledField(
                              label: 'TOPLAM (KDV DAHİL)',
                              controller: _total,
                              enabled: edit,
                              hint: '0,00',
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              warn: unsure.contains('total'),
                              onChanged: (v) => _vm.update((x) => x.copyWith(total: () => parseAmount(v)), field: 'total'),
                            ),
                          ],
                        ),
                      ),
                      SectionLabel('KDV', action: edit && !d.issued ? 'oran ekle' : null, onAction: () => _editLine(null)),
                      VatTable(doc: d, sum: _vm.linesTotal, warn: unsure.contains('lines'), onTap: edit && !d.issued ? _editLine : null),
                      SectionLabel(d.isSale ? 'TAHSİLAT' : 'GİDER TÜRÜ VE ÖDEME'),
                      Panel(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (!d.isSale) ...[
                              ChoiceChips<Category>(
                                values: Category.values,
                                value: d.category,
                                label: (c) => c.label,
                                onChanged: edit ? (c) => _vm.update((x) => x.copyWith(category: c)) : null,
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                child: Container(height: 1, color: p.line),
                              ),
                            ],
                            ChoiceChips<Payment>(
                              values: Payment.values,
                              value: d.payment,
                              label: (x) => x.label,
                              onChanged: edit ? (x) => _vm.update((y) => y.copyWith(payment: x)) : null,
                            ),
                          ],
                        ),
                      ),
                      if (advisor) ...[
                        const SectionLabel('ÖNERİLEN KAYIT'),
                        EntryTable(entries: _vm.entries),
                        if (_vm.needsAsset)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                            child: OutlinedButton(
                              onPressed: () => showAssetSheet(context, companyId: d.companyId, draft: _vm.assetDraft),
                              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), foregroundColor: p.accent),
                              child: const Text('Demirbaş kartı aç'),
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
                _actions(advisor, edit),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _actions(bool advisor, bool edit) {
    final p = MizanPalette.of(context);
    final d = _vm.doc;
    final busy = _vm.busy;
    Widget links(List<(String, VoidCallback)> items) => Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        for (final (t, f) in items)
          TextButton(
            onPressed: busy ? null : f,
            style: TextButton.styleFrom(foregroundColor: p.accent, minimumSize: const Size(48, 44)),
            child: Text(t, style: AppText.body.copyWith(fontWeight: FontWeight.w700)),
          ),
      ],
    );

    if (advisor) {
      if (!edit) return StatusLine(text: d.status.label);
      final blocked = _vm.issues.any((i) => i.level == Level.error);
      return BottomBar(
        label: blocked ? 'Sorunlu olsa da onayla' : 'Onayla',
        onPressed: busy ? null : () => _done(DocStatus.approved, 'Belge onaylandı', note: () => null),
        top: links([('Soru sor', () => _ask(reject: false)), ('Reddet', () => _ask(reject: true))]),
      );
    }
    if (!edit) {
      if (d.status != DocStatus.sent) return StatusLine(text: d.status.label);
      return BottomBar(
        label: 'Geri çek ve düzenle',
        onPressed: busy ? null : () => _vm.save(status: DocStatus.draft),
        top: Text('Müşavirin kontrolünü bekliyor.', textAlign: TextAlign.center, style: AppText.body.copyWith(color: p.ink2)),
      );
    }
    return BottomBar(
      label: _vm.isNew || d.status == DocStatus.draft ? 'Müşavire gönder' : 'Düzelttim, yeniden gönder',
      onPressed: busy ? null : () => _done(DocStatus.sent, 'Müşavire gönderildi'),
      top: links([('Taslak olarak kaydet', () => _done(DocStatus.draft, 'Taslak kaydedildi'))]),
    );
  }
}
