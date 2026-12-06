import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/repositories/ledger.dart';
import '../../../../domain/export.dart';
import '../../../../domain/models/document.dart';
import '../../../../domain/posting.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/parts.dart';

/// Aktarım dosyasının biçimi: hazır biçim, sütunlar, sayı ve tarih biçimi, belge türü kodları, hesap kodu eşlemesi.
class ExportLayoutScreen extends StatefulWidget {
  const ExportLayoutScreen({super.key, required this.companyId});
  final String companyId;

  @override
  State<ExportLayoutScreen> createState() => _ExportLayoutScreenState();
}

class _ExportLayoutScreenState extends State<ExportLayoutScreen> {
  late ExportLayout _l;
  late final TextEditingController _maxFis;
  final _types = <DocType, TextEditingController>{};
  final _accounts = <String, TextEditingController>{};

  @override
  void initState() {
    super.initState();
    final ledger = context.read<Ledger>();
    _l = ledger.exportLayout;
    _maxFis = TextEditingController(text: '${_l.maxFis}');
    for (final t in DocType.values) {
      _types[t] = TextEditingController(text: _l.docTypeCodes[t] ?? '');
    }
    // Bu firmanın kayıtlarında geçen hesaplar ve daha önce eşlenenler.
    final company = ledger.company(widget.companyId);
    final used = <String>{
      for (final d in ledger.docsOf(widget.companyId).where((d) => d.status.booked))
        for (final e in suggestEntries(d, company, config: ledger.posting)) e.account,
      ..._l.accountMap.keys,
    }.toList()..sort();
    for (final a in used) {
      _accounts[a] = TextEditingController(text: _l.accountMap[a] ?? '');
    }
  }

  @override
  void dispose() {
    _maxFis.dispose();
    for (final c in [..._types.values, ..._accounts.values]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Yazı alanlarındaki değerlerle birlikte son hâl.
  ExportLayout get _draft => _l.copyWith(
    maxFis: (int.tryParse(_maxFis.text.trim()) ?? _l.maxFis).clamp(0, 100000),
    docTypeCodes: {
      for (final e in _types.entries)
        if (e.value.text.trim().isNotEmpty) e.key: e.value.text.trim(),
    },
    accountMap: {
      for (final e in _accounts.entries)
        if (e.value.text.trim().isNotEmpty) e.key: e.value.text.trim(),
    },
  );

  void _preset(ExportLayout p) {
    setState(() => _l = p.copyWith(accountMap: _draft.accountMap));
    _maxFis.text = '${p.maxFis}';
    for (final e in _types.entries) {
      e.value.text = p.docTypeCodes[e.key] ?? '';
    }
  }

  Future<void> _rename(int i) async {
    final c = TextEditingController(text: _l.columns[i].header);
    final name = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(_l.columns[i].field.label),
        content: TextField(
          controller: c,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Sütun başlığı'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Vazgeç')),
          TextButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: const Text('Tamam')),
        ],
      ),
    );
    c.dispose();
    if (name == null || name.isEmpty) return;
    setState(() => _l = _l.copyWith(columns: [..._l.columns]..[i] = ExportColumn(_l.columns[i].field, name)));
  }

  Future<void> _save() async {
    await context.read<Ledger>().setExportLayout(_draft);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final cols = _l.columns;
    final missing = [
      for (final f in ExportField.values)
        if (!cols.any((c) => c.field == f)) f,
    ];
    final preset = switch (_draft.encode()) {
      final s when s == ExportLayout.fisAktarim.copyWith(accountMap: _draft.accountMap).encode() => 0,
      final s when s == ExportLayout.general.copyWith(accountMap: _draft.accountMap).encode() => 1,
      _ => null,
    };

    // Dar ekranda yan yana sığmadığı için seçenekler etiketin altında, tam genişlikte.
    Widget choice<T>(String label, T value, Map<T, String> options, void Function(T) set) => Padding(
      padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: AppText.row.copyWith(color: p.ink, fontSize: 15)),
          const SizedBox(height: 6),
          SegmentedButton<T>(
            segments: [for (final e in options.entries) ButtonSegment(value: e.key, label: Text(e.value))],
            selected: {value},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() => set(s.first)),
          ),
        ],
      ),
    );

    Widget field(String label, String? hint, TextEditingController c, {double width = 130, Key? key}) => Padding(
      padding: const EdgeInsets.fromLTRB(6, 2, 0, 2),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: AppText.row.copyWith(color: p.ink, fontSize: 15)),
          ),
          SizedBox(
            width: width,
            child: TextField(
              key: key,
              controller: c,
              decoration: InputDecoration(hintText: hint, isDense: true),
            ),
          ),
        ],
      ),
    );

    return Scaffold(
      body: Column(
        children: [
          TopBar(
            title: 'Dosya biçimi',
            subtitle: 'Muhasebe programına aktarım',
            trailing: TextButton(onPressed: () => _preset(ExportLayout.fisAktarim), child: const Text('Varsayılan')),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                const SectionLabel('HAZIR BİÇİM'),
                Panel(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SegmentedButton<int>(
                        segments: const [
                          ButtonSegment(value: 0, label: Text('Fiş aktarımı')),
                          ButtonSegment(value: 1, label: Text('Genel yevmiye')),
                        ],
                        selected: {?preset},
                        emptySelectionAllowed: true,
                        showSelectedIcon: false,
                        onSelectionChanged: (s) =>
                            s.isEmpty ? null : _preset(s.first == 0 ? ExportLayout.fisAktarim : ExportLayout.general),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        preset == null
                            ? 'Ayarlanmış biçim.'
                            : preset == 0
                            ? 'Muhasebe programlarının Excel fiş aktarım ekranına göre hazırlandı. İlk aktarımda programın ön izlemesinde sütunları kontrol et; farklıysa aşağıdan düzelt.'
                            : 'Hesap adı ve karşı taraf vergi numarası da olan genel dosya.',
                        style: AppText.reason.copyWith(color: p.muted, fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
                const SectionLabel('SÜTUNLAR'),
                Panel(
                  padding: const EdgeInsets.fromLTRB(6, 4, 6, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Kart rengi ListTile'ın dokunma efektini örtmesin.
                      Material(
                        type: MaterialType.transparency,
                        child: ReorderableListView(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          buildDefaultDragHandles: false,
                          // onReorderItem: [to], öğe çıkarıldıktan sonraki konumdur.
                          onReorderItem: (from, to) => setState(() {
                            final list = [...cols];
                            list.insert(to, list.removeAt(from));
                            _l = _l.copyWith(columns: list);
                          }),
                          children: [
                            for (final (i, c) in cols.indexed)
                              ListTile(
                                key: ValueKey(c.field),
                                contentPadding: const EdgeInsets.only(left: 4, right: 0),
                                leading: ReorderableDragStartListener(
                                  index: i,
                                  child: Icon(Icons.drag_indicator_rounded, color: p.muted),
                                ),
                                title: Text(c.header, style: AppText.row.copyWith(color: p.ink, fontSize: 15)),
                                subtitle: c.header == c.field.label
                                    ? null
                                    : Text(c.field.label, style: AppText.reason.copyWith(color: p.muted)),
                                onTap: () => _rename(i),
                                trailing: IconButton(
                                  tooltip: 'Sütunu çıkar',
                                  icon: Icon(Icons.close_rounded, color: p.muted),
                                  onPressed: cols.length == 1
                                      ? null
                                      : () => setState(() => _l = _l.copyWith(columns: [...cols]..removeAt(i))),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (missing.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(10, 4, 10, 0),
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              for (final f in missing)
                                ActionChip(
                                  label: Text('+ ${f.label}'),
                                  onPressed: () => setState(() => _l = _l.copyWith(columns: [...cols, ExportColumn(f, f.label)])),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(28, 8, 28, 0),
                  child: Text(
                    'Sürükleyerek sırala, başlığı değiştirmek için dokun.',
                    style: AppText.reason.copyWith(color: p.muted, fontWeight: FontWeight.w500),
                  ),
                ),
                const SectionLabel('BİÇİM'),
                Panel(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
                  child: Column(
                    children: [
                      choice('Ayraç', _l.separator, const {';': ';', ',': ',', '\t': 'Sekme'}, (v) => _l = _l.copyWith(separator: v)),
                      choice('Ondalık', _l.decimalComma, const {true: '12,50', false: '12.50'}, (v) => _l = _l.copyWith(decimalComma: v)),
                      choice('Tarih', _l.dateSep, const {'.': '31.12', '/': '31/12', '-': '31-12'}, (v) => _l = _l.copyWith(dateSep: v)),
                      choice('Sıfır tutar', _l.zeroBlank, const {false: '0,00', true: 'Boş'}, (v) => _l = _l.copyWith(zeroBlank: v)),
                      choice('Başlık satırı', _l.header, const {true: 'Var', false: 'Yok'}, (v) => _l = _l.copyWith(header: v)),
                      choice('Fiş', _l.group, {for (final g in FisGroup.values) g: g.label}, (v) => _l = _l.copyWith(group: v)),
                      choice('Kodlama', _l.cp1254, const {true: 'Windows-1254', false: 'UTF-8'}, (v) => _l = _l.copyWith(cp1254: v)),
                      field('Dosya başına en çok fiş', '0: sınırsız', _maxFis, width: 90),
                    ],
                  ),
                ),
                const SectionLabel('BELGE TÜRÜ KODLARI'),
                Panel(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                  child: Column(children: [for (final t in DocType.values) field(t.label, 'boş', _types[t]!, width: 110)]),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(28, 8, 28, 0),
                  child: Text(
                    'Kodlar her büroda programın belge türleri ekranında tanımlıdır; aynısını yaz.',
                    style: AppText.reason.copyWith(color: p.muted, fontWeight: FontWeight.w500),
                  ),
                ),
                const SectionLabel('HESAP KODU EŞLEME'),
                if (_accounts.isEmpty)
                  const EmptyNote(title: 'Henüz hesap yok', text: 'Onaylı belge oldukça kullanılan hesaplar burada listelenir.')
                else ...[
                  Panel(
                    padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                    child: Column(
                      children: [
                        for (final e in _accounts.entries)
                          field(
                            '${e.key}  ${accountNames[e.key] ?? ''}'.trim(),
                            e.key,
                            e.value,
                            width: 120,
                            key: ValueKey('hesap-${e.key}'),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(28, 8, 28, 0),
                    child: Text(
                      'Program yalnız tanımlı hesap kodunu kabul eder. Ana hesabın yerine kullandığın ayrıntı hesabı yaz (191 → 191.08); boş bırakılan aynen yazılır.',
                      style: AppText.reason.copyWith(color: p.muted, fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
              ],
            ),
          ),
          BottomBar(label: 'Kaydet', onPressed: _save),
        ],
      ),
    );
  }
}
