import 'models/company.dart';
import 'models/document.dart';
import 'money.dart';
import 'posting.dart';

/// Genel yevmiye aktarım dosyası (CSV, `;` ayraçlı, Türkçe Excel uyumlu).
/// Muhasebe programının kendi şablonu öğrenilince sütunlar ona uyarlanır.
String journalCsv(List<Doc> docs, Company company, PostingConfig config) {
  final b = StringBuffer('﻿')
    ..writeln('Fiş Sıra;Tarih;Hesap Kodu;Hesap Adı;Açıklama;Borç;Alacak;Belge Türü;Belge No;Karşı taraf VKN/TCKN');
  var no = 0;
  final sorted = [...docs]..sort((a, b) => (a.date ?? a.createdAt).compareTo(b.date ?? b.createdAt));
  for (final d in sorted) {
    final entries = suggestEntries(d, company, config: config);
    if (entries.isEmpty) continue;
    no++;
    final date = d.date ?? d.createdAt;
    final day = '${_pad(date.day)}.${_pad(date.month)}.${date.year}';
    final what = [d.partyName ?? d.type.label, d.isSale ? 'Satış' : d.category.label].join(' - ');
    for (final e in entries) {
      b.writeln([
        no,
        day,
        e.account,
        e.name,
        e.note == null ? what : '$what (${e.note})',
        e.debit == 0 ? '' : tl(e.debit, symbol: false),
        e.credit == 0 ? '' : tl(e.credit, symbol: false),
        d.type.label,
        d.number ?? '',
        d.partyTaxId ?? '',
      ].map(_cell).join(';'));
    }
  }
  return b.toString();
}

String _pad(int v) => v.toString().padLeft(2, '0');

/// CSV hücresi. Formül gibi başlayan metin (= + - @ sekme) Excel'de çalışmasın diye başına ' konur;
/// ayraç, tırnak ya da satır sonu içeren hücre tırnak içine alınır.
String csvCell(Object v) => _cell(v);

String _cell(Object v) {
  var s = '$v';
  if (v is String && s.isNotEmpty && const ['=', '+', '-', '@', '\t', '\r'].contains(s[0])) s = "'$s";
  final quote = s.contains(';') || s.contains('"') || s.contains('\n') || s.contains('\r');
  return quote ? '"${s.replaceAll('"', '""')}"' : s;
}
