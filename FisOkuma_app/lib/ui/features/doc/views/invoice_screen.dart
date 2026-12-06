import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/repositories/ledger.dart';
import '../../../../data/services/pdf_service.dart';
import '../../../../domain/ids.dart';
import '../../../../domain/models/document.dart';
import '../../../../domain/money.dart';
import '../../../../domain/tax_ids.dart';
import '../../../../domain/ubl.dart';
import '../../../core/format.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/fields.dart';
import '../../../core/widgets/parts.dart';
import '../../books/views/books_parts.dart';
import '../../start/views/company_form_screen.dart';
import 'doc_screen.dart';

/// Satış faturası kesme: kalemler, alıcı, toplamlar. Çıktı PDF ve UBL-TR XML.
class InvoiceScreen extends StatefulWidget {
  const InvoiceScreen({super.key, required this.companyId, this.doc});
  final String companyId;
  final Doc? doc;

  @override
  State<InvoiceScreen> createState() => _InvoiceScreenState();
}

class _InvoiceScreenState extends State<InvoiceScreen> {
  late final Doc? _d = widget.doc;
  late DocType _type = _d?.type ?? DocType.eArchive;
  late final _name = TextEditingController(text: _d?.partyName);
  late final _taxId = TextEditingController(text: _d?.partyTaxId == '11111111111' ? '' : _d?.partyTaxId);
  late final _office = TextEditingController(text: _d?.partyTaxOffice);
  late final _address = TextEditingController(text: _d?.partyAddress);
  late final _note = TextEditingController(text: _d?.note);
  late DateTime _date = _d?.day ?? DateTime.now();
  late Payment _payment = _d?.payment ?? Payment.credit;
  late final List<InvoiceItem> _items = [...?_d?.items];
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _taxId, _office, _address, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _item([int? index]) async {
    final r = await showModalBottomSheet<(InvoiceItem?,)>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ItemSheet(item: index == null ? null : _items[index]),
    );
    if (r == null) return;
    setState(() {
      if (index == null) {
        if (r.$1 != null) _items.add(r.$1!);
      } else if (r.$1 == null) {
        _items.removeAt(index);
      } else {
        _items[index] = r.$1!;
      }
    });
  }

  Future<void> _save() async {
    final ledger = context.read<Ledger>();
    final id = _taxId.text.trim();
    final error = _name.text.trim().isEmpty
        ? 'Alıcının adını yaz.'
        : _items.isEmpty
        ? 'En az bir kalem ekle.'
        : (_type == DocType.eInvoice && id.length != 10 && id.length != 11)
        ? 'e-Fatura için alıcının VKN ya da TCKN\'si gerekli.'
        : (id.isNotEmpty && !isValidTaxId(id))
        ? 'Vergi numarası geçersiz.'
        : null;
    setState(() => _error = error);
    if (error != null) return;
    final lines = linesOf(_items);
    final seq = ledger.docsOf(widget.companyId).where((d) => d.issued && d.day.year == _date.year).length + 1;
    final base = widget.doc ?? Doc(companyId: widget.companyId, createdAt: DateTime.now());
    final doc = base.copyWith(
      direction: Direction.sale,
      type: _type,
      source: DocSource.manual,
      status: widget.doc?.status ?? (ledger.role == Role.advisor ? DocStatus.approved : DocStatus.sent),
      partyName: () => _name.text.trim(),
      partyTaxId: () => id.isEmpty ? '11111111111' : id,
      partyTaxOffice: _office.text.trim(),
      partyAddress: _address.text.trim(),
      number: () => base.number ?? invoiceNumber('MZN', _date.year, seq),
      ettn: () => base.ettn ?? uuid4(),
      date: () => _date,
      items: List.of(_items),
      lines: lines,
      total: () => r2(lines.fold(0.0, (a, l) => a + l.gross)),
      payment: _payment,
      note: () => _note.text.trim().isEmpty ? null : _note.text.trim(),
    );
    final saved = await ledger.saveDoc(doc);
    if (!mounted) return;
    final fresh = ledger.doc(saved);
    if (widget.doc != null || fresh == null) {
      Navigator.pop(context);
    } else {
      Navigator.pushReplacement(context, MaterialPageRoute<void>(builder: (_) => DocScreen(doc: fresh)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final ledger = context.watch<Ledger>();
    final company = ledger.company(widget.companyId);
    final lines = linesOf(_items);
    final base = r2(lines.fold(0.0, (a, l) => a + l.base));
    final vat = r2(lines.fold(0.0, (a, l) => a + l.vat));
    return Scaffold(
      body: Column(
        children: [
          TopBar(title: widget.doc == null ? 'Fatura kes' : 'Faturayı düzenle', subtitle: company.name),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 20),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: SegmentedButton<DocType>(
                    segments: const [
                      ButtonSegment(value: DocType.eArchive, label: Text('e-Arşiv')),
                      ButtonSegment(value: DocType.eInvoice, label: Text('e-Fatura')),
                    ],
                    selected: {_type},
                    showSelectedIcon: false,
                    onSelectionChanged: (s) => setState(() => _type = s.first),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(28, 8, 28, 0),
                  child: Text(
                    _type == DocType.eInvoice
                        ? 'Alıcı e-Fatura mükellefiyse. GİB listesinde kayıtlı olmalı.'
                        : 'Alıcı e-Fatura mükellefi değilse ya da bireyse.',
                    style: AppText.reason.copyWith(color: p.muted, fontWeight: FontWeight.w500),
                  ),
                ),
                if (company.address.isEmpty || company.taxOffice.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    child: OutlinedButton(
                      onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => CompanyFormScreen(company: company))),
                      style: OutlinedButton.styleFrom(foregroundColor: p.warn, minimumSize: const Size.fromHeight(44)),
                      child: const Text('Firma adresi ve vergi dairesi eksik, ekle'),
                    ),
                  ),
                const SectionLabel('ALICI'),
                Panel(
                  child: Column(
                    children: [
                      LabeledField(label: 'AD SOYAD / UNVAN', controller: _name, hint: 'Örn. Lezzet Restoran Ltd.'),
                      LabeledField(
                        label: 'VKN / TCKN',
                        controller: _taxId,
                        hint: _type == DocType.eArchive ? 'Bireyse boş bırakılabilir' : '10 ya da 11 hane',
                        keyboardType: TextInputType.number,
                      ),
                      LabeledField(label: 'VERGİ DAİRESİ', controller: _office, hint: 'Örn. Kadıköy'),
                      LabeledField(label: 'ADRES', controller: _address, hint: 'Cadde no, İlçe/İl'),
                    ],
                  ),
                ),
                SectionLabel('KALEMLER', action: 'kalem ekle', onAction: _item),
                Panel(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                  child: Column(
                    children: [
                      if (_items.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(14),
                          child: Text('Henüz kalem yok', style: AppText.body.copyWith(color: p.muted)),
                        ),
                      for (var i = 0; i < _items.length; i++)
                        InkWell(
                          onTap: () => _item(i),
                          borderRadius: BorderRadius.circular(10),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(_items[i].name, style: AppText.row.copyWith(color: p.ink)),
                                      Text(
                                        '${_qty(_items[i].qty)} ${_items[i].unit} × ${tl(_items[i].price)} · KDV %${_items[i].rate}',
                                        style: AppText.reason.copyWith(color: p.muted, fontWeight: FontWeight.w500),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(tl(_items[i].base), style: AppText.amount.copyWith(color: p.ink)),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SectionLabel('ÖDEME VE TARİH'),
                Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final x in Payment.values)
                            ChoiceChip(label: Text(x.label), selected: _payment == x, onSelected: (_) => setState(() => _payment = x)),
                        ],
                      ),
                      TextButton(
                        onPressed: () async {
                          final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2020), lastDate: DateTime.now().add(const Duration(days: 7)));
                          if (d != null) setState(() => _date = d);
                        },
                        child: Text('Fatura tarihi ${dotDate(_date)}'),
                      ),
                      LabeledField(label: 'NOT', controller: _note, hint: 'İsteğe bağlı'),
                    ],
                  ),
                ),
                const SectionLabel('TOPLAM'),
                Panel(
                  child: Column(
                    children: [
                      AmountRow('Mal hizmet toplamı', base),
                      for (final l in lines) AmountRow('KDV %${l.rate}', l.vat),
                      const Rule(),
                      AmountRow('Ödenecek', r2(base + vat), strong: true),
                    ],
                  ),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(28, 12, 28, 0),
                    child: Text(_error!, style: AppText.body.copyWith(color: p.err)),
                  ),
                const FootNote(
                  'Uygulama faturayı GİB\'e göndermez. PDF ve UBL-TR XML üretir; XML entegratör portalına ya da GİB e-Arşiv portalına aktarılıp mali mühürle imzalanınca geçerli olur.',
                ),
              ],
            ),
          ),
          BottomBar(label: widget.doc == null ? 'Faturayı kaydet' : 'Değişiklikleri kaydet', onPressed: _save),
        ],
      ),
    );
  }
}

String _qty(double q) => q % 1 == 0 ? '${q.toInt()}' : tl(q, symbol: false);

/// Kalem ekle/düzenle. (null,) dönerse kalem silinir.
class _ItemSheet extends StatefulWidget {
  const _ItemSheet({this.item});
  final InvoiceItem? item;

  @override
  State<_ItemSheet> createState() => _ItemSheetState();
}

class _ItemSheetState extends State<_ItemSheet> {
  late final _name = TextEditingController(text: widget.item?.name);
  late final _qtyC = TextEditingController(text: widget.item == null ? '1' : _qty(widget.item!.qty));
  late final _price = TextEditingController(text: widget.item == null ? '' : tl(widget.item!.price, symbol: false));
  late String _unit = widget.item?.unit ?? 'Adet';
  late int _rate = widget.item?.rate ?? 20;

  @override
  void dispose() {
    _name.dispose();
    _qtyC.dispose();
    _price.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final qty = parseAmount(_qtyC.text);
    final price = parseAmount(_price.text);
    final ok = _name.text.trim().isNotEmpty && qty != null && qty > 0 && price != null && price > 0;
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, MediaQuery.viewInsetsOf(context).bottom + 16),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Kalem', textAlign: TextAlign.center, style: AppText.title.copyWith(color: p.ink, fontSize: 19)),
            LabeledField(label: 'MAL / HİZMET', controller: _name, hint: 'Örn. Danışmanlık hizmeti', onChanged: (_) => setState(() {})),
            Row(
              children: [
                Expanded(
                  child: LabeledField(
                    label: 'MİKTAR',
                    controller: _qtyC,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: LabeledField(
                    label: 'BİRİM FİYAT (KDV HARİÇ)',
                    controller: _price,
                    hint: '0,00',
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final u in unitCodes.keys)
                  ChoiceChip(label: Text(u), selected: _unit == u, onSelected: (_) => setState(() => _unit = u)),
              ],
            ),
            const SizedBox(height: 10),
            SegmentedButton<int>(
              segments: [for (final r in const [0, 1, 10, 20]) ButtonSegment(value: r, label: Text('%$r'))],
              selected: {_rate},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => _rate = s.first),
            ),
            if (ok)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: AmountRow('Tutar (KDV hariç)', r2(qty * price)),
              ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: ok
                  ? () => Navigator.pop(context, (InvoiceItem(name: _name.text.trim(), qty: qty, unit: _unit, price: price, rate: _rate),))
                  : null,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), backgroundColor: p.accent),
              child: Text('Tamam', style: AppText.button.copyWith(fontSize: 16)),
            ),
            if (widget.item != null)
              TextButton(
                onPressed: () => Navigator.pop(context, (null,)),
                style: TextButton.styleFrom(foregroundColor: p.err),
                child: const Text('Kalemi sil'),
              ),
          ],
        ),
      ),
    );
  }
}

/// Belge ekranında kesilen faturanın kalemleri ve çıktıları.
class IssuedInvoice extends StatelessWidget {
  const IssuedInvoice({super.key, required this.doc, this.editable = false});
  final Doc doc;
  final bool editable;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final ledger = context.read<Ledger>();
    final company = ledger.company(doc.companyId);
    final name = doc.number ?? 'fatura';
    return Column(
      children: [
        SectionLabel('KESİLEN FATURA', action: editable ? 'düzenle' : null, onAction: () => Navigator.pushReplacement(
          context,
          MaterialPageRoute<void>(builder: (_) => InvoiceScreen(companyId: doc.companyId, doc: doc)),
        )),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('No $name', style: AppText.row.copyWith(color: p.ink, fontWeight: FontWeight.w600)),
              Text('ETTN ${doc.ettn ?? '-'}', style: AppText.reason.copyWith(color: p.muted, fontWeight: FontWeight.w500)),
              const SizedBox(height: 4),
              for (final it in doc.items) AmountRow(it.name, it.base, detail: '${_qty(it.qty)} ${it.unit} × ${tl(it.price)} · %${it.rate}'),
              Row(
                children: [
                  Expanded(
                    child: TextButton.icon(
                      onPressed: () async => shareFile(await invoicePdf(doc, company), '$name.pdf', 'application/pdf', title: 'Fatura $name'),
                      icon: const Icon(Icons.picture_as_pdf_outlined),
                      label: const Text('PDF paylaş'),
                    ),
                  ),
                  Expanded(
                    child: TextButton.icon(
                      onPressed: () => shareFile(utf8.encode(ublInvoice(doc, company)), '$name.xml', 'application/xml', title: 'UBL-TR $name'),
                      icon: const Icon(Icons.code_rounded),
                      label: const Text('XML paylaş'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
