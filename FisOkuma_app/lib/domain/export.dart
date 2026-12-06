import 'dart:convert';

import 'models/company.dart';
import 'models/document.dart';
import 'posting.dart';

/// Aktarım dosyasındaki bir alan; [label] varsayılan sütun başlığıdır.
enum ExportField {
  fisNo('Fiş No'),
  fisDate('Fiş Tarihi'),
  account('Hesap Kodu'),
  accountName('Hesap Adı'),
  docNo('Evrak No'),
  docDate('Evrak Tarihi'),
  note('Açıklama'),
  debit('Borç'),
  credit('Alacak'),
  quantity('Miktar'),
  docType('Belge Türü'),
  partyTaxId('Karşı taraf VKN/TCKN');

  const ExportField(this.label);
  final String label;
}

/// Fişe bölme: her belge ayrı fiş ya da her gün tek fiş.
enum FisGroup {
  document('Belge başına'),
  day('Gün başına');

  const FisGroup(this.label);
  final String label;
}

class ExportColumn {
  const ExportColumn(this.field, this.header);
  final ExportField field;
  final String header;
}

/// Muhasebe programının içe aktarma biçimi. Müşavir hazır biçimi seçip sütunları, sırayı, başlıkları,
/// ayracı, sayı ve tarih biçimini, belge türü kodlarını ve hesap kodu eşlemesini değiştirebilir.
class ExportLayout {
  const ExportLayout({
    required this.columns,
    this.separator = ';',
    this.decimalComma = true,
    this.header = true,
    this.zeroBlank = false,
    this.dateSep = '.',
    this.group = FisGroup.document,
    this.maxFis = 0,
    this.maxRows = 400,
    this.cp1254 = false,
    this.docTypeCodes = const {},
    this.accountMap = const {},
  });

  final List<ExportColumn> columns;
  final String separator;
  final bool decimalComma;
  final bool header;

  /// Sıfır tutar boş hücre mi, "0,00" mı.
  final bool zeroBlank;
  final String dateSep;
  final FisGroup group;

  /// Dosya başına en çok fiş (0: sınırsız). Fazlası yeni dosyaya geçer.
  final int maxFis;

  /// Fiş başına en çok satır; günlük fişte aşılırsa yeni fiş açılır.
  final int maxRows;

  /// Windows-1254 (Türkçe) kodlama; değilse UTF-8 (BOM'lu).
  final bool cp1254;

  /// Belge türü sütununa yazılacak kod; tanımsız türde boş.
  final Map<DocType, String> docTypeCodes;

  /// Ana hesap → programdaki ayrıntı hesap (ör. 191 → 191.08).
  final Map<String, String> accountMap;

  /// Yaygın bir programın Excel Veri Aktarımı ekranındaki alanlardan tahmin edilen biçim: ; ayraç,
  /// Fiş No + Fiş Tarihi ile gruplama, dosya başına 50 fiş, fiş başına 400 satır. Kesin şablon gelince güncellenir.
  static const fisAktarim = ExportLayout(
    columns: [
      ExportColumn(ExportField.fisNo, 'Fiş No'),
      ExportColumn(ExportField.fisDate, 'Fiş Tarihi'),
      ExportColumn(ExportField.account, 'Hesap Kodu'),
      ExportColumn(ExportField.docNo, 'Evrak No'),
      ExportColumn(ExportField.docDate, 'Evrak Tarihi'),
      ExportColumn(ExportField.note, 'Açıklama'),
      ExportColumn(ExportField.debit, 'Borç'),
      ExportColumn(ExportField.credit, 'Alacak'),
      ExportColumn(ExportField.quantity, 'Miktar'),
      ExportColumn(ExportField.docType, 'Belge Türü'),
    ],
    maxFis: 50,
    cp1254: true,
    docTypeCodes: {DocType.eInvoice: 'EF'},
  );

  /// Önceki sürümün genel yevmiye dosyası.
  static final general = ExportLayout(
    columns: const [
      ExportColumn(ExportField.fisNo, 'Fiş Sıra'),
      ExportColumn(ExportField.fisDate, 'Tarih'),
      ExportColumn(ExportField.account, 'Hesap Kodu'),
      ExportColumn(ExportField.accountName, 'Hesap Adı'),
      ExportColumn(ExportField.note, 'Açıklama'),
      ExportColumn(ExportField.debit, 'Borç'),
      ExportColumn(ExportField.credit, 'Alacak'),
      ExportColumn(ExportField.docType, 'Belge Türü'),
      ExportColumn(ExportField.docNo, 'Belge No'),
      ExportColumn(ExportField.partyTaxId, 'Karşı taraf VKN/TCKN'),
    ],
    zeroBlank: true,
    docTypeCodes: {for (final t in DocType.values) t: t.label},
  );

  ExportLayout copyWith({
    List<ExportColumn>? columns,
    String? separator,
    bool? decimalComma,
    bool? header,
    bool? zeroBlank,
    String? dateSep,
    FisGroup? group,
    int? maxFis,
    bool? cp1254,
    Map<DocType, String>? docTypeCodes,
    Map<String, String>? accountMap,
  }) => ExportLayout(
    columns: columns ?? this.columns,
    separator: separator ?? this.separator,
    decimalComma: decimalComma ?? this.decimalComma,
    header: header ?? this.header,
    zeroBlank: zeroBlank ?? this.zeroBlank,
    dateSep: dateSep ?? this.dateSep,
    group: group ?? this.group,
    maxFis: maxFis ?? this.maxFis,
    maxRows: maxRows,
    cp1254: cp1254 ?? this.cp1254,
    docTypeCodes: docTypeCodes ?? this.docTypeCodes,
    accountMap: accountMap ?? this.accountMap,
  );

  Map<String, Object?> toJson() => {
    'columns': [
      for (final c in columns) [c.field.name, c.header],
    ],
    'separator': separator,
    'decimalComma': decimalComma,
    'header': header,
    'zeroBlank': zeroBlank,
    'dateSep': dateSep,
    'group': group.name,
    'maxFis': maxFis,
    'cp1254': cp1254,
    'docTypeCodes': {for (final e in docTypeCodes.entries) e.key.name: e.value},
    'accountMap': accountMap,
  };

  /// Saklanan ayar; tanınmayan değerler varsayılandan (fiş aktarımı) alınır.
  static ExportLayout fromJson(Map<String, Object?> m) {
    const d = fisAktarim;
    T pick<T>(String k, T fallback) => m[k] is T ? m[k] as T : fallback;
    final cols = <ExportColumn>[
      for (final c in pick<List<Object?>>('columns', const []))
        if (c is List && c.length == 2 && c[1] is String)
          if (ExportField.values.where((f) => f.name == c[0]).firstOrNull case final f?) ExportColumn(f, c[1] as String),
    ];
    return ExportLayout(
      columns: cols.isEmpty ? d.columns : cols,
      separator: const [';', ',', '\t'].contains(m['separator']) ? m['separator'] as String : d.separator,
      decimalComma: pick('decimalComma', d.decimalComma),
      header: pick('header', d.header),
      zeroBlank: pick('zeroBlank', d.zeroBlank),
      dateSep: const ['.', '/', '-'].contains(m['dateSep']) ? m['dateSep'] as String : d.dateSep,
      group: FisGroup.values.where((g) => g.name == m['group']).firstOrNull ?? d.group,
      maxFis: m['maxFis'] is int && (m['maxFis'] as int) >= 0 ? m['maxFis'] as int : d.maxFis,
      cp1254: pick('cp1254', d.cp1254),
      docTypeCodes: {
        for (final e in pick<Map<String, Object?>>('docTypeCodes', const {}).entries)
          if (DocType.values.where((t) => t.name == e.key).firstOrNull case final t? when e.value is String) t: e.value as String,
      },
      accountMap: {
        for (final e in pick<Map<String, Object?>>('accountMap', const {}).entries)
          if (e.value is String && (e.value as String).trim().isNotEmpty) e.key: (e.value as String).trim(),
      },
    );
  }

  static ExportLayout decode(String? s) {
    if (s == null) return fisAktarim;
    try {
      final m = jsonDecode(s);
      return m is Map<String, Object?> ? fromJson(m) : fisAktarim;
    } on FormatException {
      return fisAktarim;
    }
  }

  String encode() => jsonEncode(toJson());
}

/// Onaylı belgelerin aktarım dosyaları (metin). [ExportLayout.maxFis] aşılınca birden çok dosya döner.
List<String> journalFiles(List<Doc> docs, Company company, PostingConfig config, ExportLayout l) {
  final sorted = [...docs]..sort((a, b) => (a.date ?? a.createdAt).compareTo(b.date ?? b.createdAt));
  final headerRow = '${l.columns.map((c) => _cell(c.header, l.separator)).join(l.separator)}\n';
  final files = <String>[];
  StringBuffer? out;
  var fisInFile = 0, fisNo = 0, rowsInFis = 0;
  String? fisKey;

  String amount(double v) {
    if (v == 0 && l.zeroBlank) return '';
    final s = v.toStringAsFixed(2);
    return l.decimalComma ? s.replaceAll('.', ',') : s;
  }

  String day(DateTime t) => [t.day.toString().padLeft(2, '0'), t.month.toString().padLeft(2, '0'), '${t.year}'].join(l.dateSep);

  StringBuffer newFis(String key) {
    fisNo++;
    fisKey = key;
    rowsInFis = 0;
    var o = out;
    if (o == null || (l.maxFis > 0 && fisInFile == l.maxFis)) {
      if (o != null) files.add(o.toString());
      o = out = StringBuffer();
      fisInFile = 0;
      if (l.header) o.write(headerRow);
    }
    fisInFile++;
    return o;
  }

  for (final d in sorted) {
    final entries = suggestEntries(d, company, config: config);
    if (entries.isEmpty) continue;
    final date = d.date ?? d.createdAt;
    final key = l.group == FisGroup.day ? day(date) : '${d.id ?? identityHashCode(d)}';
    final o = key != fisKey || rowsInFis + entries.length > l.maxRows ? newFis(key) : out!;
    rowsInFis += entries.length;
    final what = [d.partyName ?? d.type.label, d.isSale ? 'Satış' : d.category.label].join(' - ');
    for (final e in entries) {
      Object value(ExportField f) => switch (f) {
        ExportField.fisNo => fisNo,
        ExportField.fisDate || ExportField.docDate => day(date),
        ExportField.account => l.accountMap[e.account] ?? e.account,
        ExportField.accountName => e.name,
        ExportField.docNo => d.number ?? '',
        ExportField.note => e.note == null ? what : '$what (${e.note})',
        ExportField.debit => amount(e.debit),
        ExportField.credit => amount(e.credit),
        ExportField.quantity => '',
        ExportField.docType => l.docTypeCodes[d.type] ?? '',
        ExportField.partyTaxId => d.partyTaxId ?? '',
      };
      o.writeln(l.columns.map((c) => _cell(value(c.field), l.separator)).join(l.separator));
    }
  }
  if (out != null) files.add(out.toString());
  if (files.isEmpty) files.add(l.header ? headerRow : '');
  return files;
}

/// Önceki sürümle uyumlu tek dosya (genel yevmiye, BOM'lu metin).
String journalCsv(List<Doc> docs, Company company, PostingConfig config) => '﻿${journalFiles(docs, company, config, ExportLayout.general).join()}';

/// Dosyaya yazılacak baytlar: Windows-1254 ya da BOM'lu UTF-8.
List<int> exportBytes(String s, {required bool cp1254}) {
  if (!cp1254) return [0xEF, 0xBB, 0xBF, ...utf8.encode(s)];
  return [
    for (final r in s.runes)
      if (r < 0x80)
        r
      else if (_cp1254[r] case final b?)
        b
      else if (r >= 0xA0 && r <= 0xFF && !_cp1254Taken.contains(r))
        r
      else
        0x3F, // ?
  ];
}

/// Windows-1254'te Latin-1'den farklı olan karakterler.
const _cp1254 = {
  0x20AC: 0x80, 0x201A: 0x82, 0x0192: 0x83, 0x201E: 0x84, 0x2026: 0x85, 0x2020: 0x86, 0x2021: 0x87, 0x02C6: 0x88,
  0x2030: 0x89, 0x0160: 0x8A, 0x2039: 0x8B, 0x0152: 0x8C, 0x2018: 0x91, 0x2019: 0x92, 0x201C: 0x93, 0x201D: 0x94,
  0x2022: 0x95, 0x2013: 0x96, 0x2014: 0x97, 0x02DC: 0x98, 0x2122: 0x99, 0x0161: 0x9A, 0x203A: 0x9B, 0x0153: 0x9C,
  0x0178: 0x9F, 0x011E: 0xD0, 0x0130: 0xDD, 0x015E: 0xDE, 0x011F: 0xF0, 0x0131: 0xFD, 0x015F: 0xFE,
};

/// Latin-1'de olup Windows-1254'te Türkçe harfe verilmiş konumlar (Ð Ý Þ ð ý þ).
const _cp1254Taken = {0xD0, 0xDD, 0xDE, 0xF0, 0xFD, 0xFE};

/// CSV hücresi (; ayraçlı). Formül gibi başlayan metin (= + - @ sekme) Excel'de çalışmasın diye başına ' konur;
/// ayraç, tırnak ya da satır sonu içeren hücre tırnak içine alınır.
String csvCell(Object v) => _cell(v, ';');

String _cell(Object v, String sep) {
  var s = '$v';
  if (v is String && s.isNotEmpty && const ['=', '+', '-', '@', '\t', '\r'].contains(s[0])) s = "'$s";
  final quote = s.contains(sep) || s.contains('"') || s.contains('\n') || s.contains('\r');
  return quote ? '"${s.replaceAll('"', '""')}"' : s;
}
