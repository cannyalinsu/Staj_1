import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/services/api_client.dart' show ApiException;
import '../../../../data/repositories/ledger.dart';
import '../../../../domain/models/company.dart';
import '../../../../domain/tax_ids.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/fields.dart';
import '../../../core/widgets/parts.dart';

/// Firma bilgisi: mükellefin kendi firması ya da müşavirin eklediği mükellef.
class CompanyFormScreen extends StatefulWidget {
  const CompanyFormScreen({super.key, this.company, this.mine = false});

  final Company? company;
  final bool mine;

  @override
  State<CompanyFormScreen> createState() => _CompanyFormScreenState();
}

class _CompanyFormScreenState extends State<CompanyFormScreen> {
  late final _name = TextEditingController(text: widget.company?.name);
  late final _taxId = TextEditingController(text: widget.company?.taxId);
  late final _office = TextEditingController(text: widget.company?.taxOffice);
  late final _address = TextEditingController(text: widget.company?.address);
  late BookType _book = widget.company?.bookType ?? BookType.balance;
  late bool _car = widget.company?.hasCar ?? false;
  bool _tried = false;

  @override
  void dispose() {
    _name.dispose();
    _taxId.dispose();
    _office.dispose();
    _address.dispose();
    super.dispose();
  }

  String? get _taxError {
    final t = _taxId.text.trim();
    if (!_tried && t.length < 10) return null;
    if (t.isEmpty) return 'GEREKLİ';
    return isValidTaxId(t) && !isPlaceholderId(t) ? null : 'GEÇERSİZ';
  }

  Future<void> _save() async {
    setState(() => _tried = true);
    if (_name.text.trim().isEmpty || _taxError != null) return;
    final c = (widget.company ?? Company(name: '', taxId: '')).copyWith(
      name: _name.text.trim(),
      taxId: _taxId.text.trim(),
      bookType: _book,
      hasCar: _car,
      taxOffice: _office.text.trim(),
      address: _address.text.trim(),
    );
    final ledger = context.read<Ledger>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ledger.saveCompany(c, mine: widget.mine);
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    if (mounted && Navigator.canPop(context)) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final c = widget.company!;
    final ledger = context.read<Ledger>();
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _DeleteDialog(name: c.name, server: ledger.api),
    );
    if (ok != true) return;
    final err = await ledger.deleteCompany(c.id!);
    if (err != null) {
      messenger.showSnackBar(SnackBar(content: Text(err)));
      return;
    }
    nav.popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final first = widget.mine && widget.company == null;
    return Scaffold(
      body: Column(
        children: [
          TopBar(
            title: first ? 'Firman' : (widget.company == null ? 'Yeni mükellef' : 'Firma bilgisi'),
            subtitle: first ? 'Fişlerin doğru firmaya yazılması ve kontrol için gerekli.' : null,
            back: !first,
            leading: first
                ? IconButton(
                    tooltip: 'Rol seçimine dön',
                    onPressed: () => context.read<Ledger>().setRole(null),
                    icon: Icon(Icons.arrow_back_rounded, color: p.ink),
                  )
                : null,
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                Panel(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                  child: Column(
                    children: [
                      LabeledField(
                        label: 'FİRMA ÜNVANI',
                        controller: _name,
                        hint: 'Örn. Yılmaz Gıda Ltd.',
                        error: _tried && _name.text.trim().isEmpty ? 'GEREKLİ' : null,
                        onChanged: (_) => setState(() {}),
                      ),
                      LabeledField(
                        label: 'VERGİ NO YA DA T.C. KİMLİK NO',
                        controller: _taxId,
                        hint: '10 ya da 11 hane',
                        keyboardType: TextInputType.number,
                        formatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(11)],
                        error: _taxError,
                        onChanged: (_) => setState(() {}),
                      ),
                      LabeledField(label: 'VERGİ DAİRESİ', controller: _office, hint: 'Fatura için, örn. Kadıköy'),
                      LabeledField(label: 'ADRES', controller: _address, hint: 'Cadde no, İlçe/İl'),
                    ],
                  ),
                ),
                const SectionLabel('DEFTER TÜRÜ'),
                Panel(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
                  child: ChoiceRows<BookType>(
                    values: BookType.values,
                    value: _book,
                    label: (b) => b.label,
                    detail: (b) => switch (b) {
                      BookType.balance => 'Şirketler ve büyük işletmeler; yevmiye kaydı',
                      BookType.business => 'Küçük esnaf; gelir-gider defteri',
                      BookType.freelance => 'Avukat, mimar, danışman; serbest meslek defteri',
                    },
                    onChanged: (b) => setState(() => _book = b),
                  ),
                ),
                const SizedBox(height: 14),
                Panel(
                  padding: const EdgeInsets.fromLTRB(18, 8, 10, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Binek otomobil var', style: AppText.row.copyWith(color: p.ink)),
                            Text(
                              'Akaryakıt ve otopark giderinin %70\'i gider yazılır',
                              style: AppText.reason.copyWith(color: p.muted, fontWeight: FontWeight.w500),
                            ),
                          ],
                        ),
                      ),
                      Switch(value: _car, onChanged: (v) => setState(() => _car = v)),
                    ],
                  ),
                ),
                if (widget.company?.id != null && context.read<Ledger>().canDeleteCompany(widget.company!)) ...[
                  const SizedBox(height: 20),
                  Center(
                    child: TextButton(
                      onPressed: _delete,
                      style: TextButton.styleFrom(foregroundColor: p.err, minimumSize: const Size(48, 48)),
                      child: Text('Firmayı sil', style: AppText.body.copyWith(fontWeight: FontWeight.w700)),
                    ),
                  ),
                ],
              ],
            ),
          ),
          BottomBar(label: first ? 'Devam et' : 'Kaydet', onPressed: _save),
        ],
      ),
    );
  }
}

/// Kalıcı silme onayı: saklama yükümlülüğü hatırlatılır, kutu işaretlenmeden silinmez.
class _DeleteDialog extends StatefulWidget {
  const _DeleteDialog({required this.name, required this.server});
  final String name;

  /// Sunucuda yalnız belgesi ve kaydı olmayan firma silinir (yasal saklama).
  final bool server;

  @override
  State<_DeleteDialog> createState() => _DeleteDialogState();
}

class _DeleteDialogState extends State<_DeleteDialog> {
  bool _ok = false;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    return AlertDialog(
      title: const Text('Firma silinsin mi?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.server
                ? '${widget.name} sunucudan silinir; mükellef bağlantıları, çalışan atamaları ve davet kodları da gider. '
                      'Geri alınamaz.\n\nYalnız belgesi ve kaydı (demirbaş, personel, cari) olmayan firma silinebilir; '
                      'örneğin yanlış açılan firma.'
                : '${widget.name} firmasının belgeleri, görselleri, demirbaşları, personeli ve cari kayıtları kalıcı olarak silinir. '
                      'Geri alınamaz.\n\nVergi Usul Kanunu\'na göre defter ve belgeler 5 yıl saklanmalıdır; silmeden önce dışa aktar.',
          ),
          const SizedBox(height: 8),
          CheckboxListTile(
            value: _ok,
            onChanged: (v) => setState(() => _ok = v ?? false),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(widget.server ? 'Silmek istediğimi onaylıyorum' : 'Kayıtları dışa aktardım ya da saklamam gerekmiyor'),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Vazgeç')),
        TextButton(
          onPressed: _ok ? () => Navigator.pop(context, true) : null,
          style: TextButton.styleFrom(foregroundColor: p.err),
          child: const Text('Kalıcı olarak sil'),
        ),
      ],
    );
  }
}
