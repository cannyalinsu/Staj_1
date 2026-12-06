import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../../domain/models/company.dart';
import '../../domain/models/document.dart';
import '../../domain/money.dart';
import '../../domain/payroll.dart';
import '../../domain/returns.dart';

const _ink = PdfColor.fromInt(0xFF1E2A4A);
const _muted = PdfColor.fromInt(0xFF6B7280);
const _line = PdfColor.fromInt(0xFFE3E6EC);

pw.ThemeData? _theme;

/// Türkçe harfler için uygulamanın Figtree yazı tipi.
Future<pw.ThemeData> _fonts() async => _theme ??= pw.ThemeData.withFont(
  base: pw.Font.ttf(await rootBundle.load('assets/fonts/Figtree-400.ttf')),
  bold: pw.Font.ttf(await rootBundle.load('assets/fonts/Figtree-700.ttf')),
);

String _tl(double v) => tl(v, symbol: false);
String _date(DateTime d) => '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

Future<Directory> _shareDir() async => Directory(p.join((await getTemporaryDirectory()).path, 'paylasim'));

/// Paylaşılan mali dosyaları (PDF, XML, CSV) önbellekten siler. Açılışta, çıkışta ve her yeni paylaşımda çağrılır;
/// paylaşımdan hemen sonra silinmez çünkü alan uygulama dosyayı geç okuyabilir.
Future<void> clearShared() async {
  try {
    final dir = await _shareDir();
    if (await dir.exists()) await dir.delete(recursive: true);
    // Eski sürümler doğrudan geçici klasöre yazıyordu.
    await for (final f in dir.parent.list()) {
      if (f is File && RegExp(r'\.(pdf|xml|csv)$').hasMatch(f.path)) await f.delete();
    }
  } catch (_) {}
}

/// Paylaşım için yeni dosya yolu; öncekiler silinir.
Future<File> shareTarget(String name) async {
  await clearShared();
  final dir = await (await _shareDir()).create(recursive: true);
  return File(p.join(dir.path, name.replaceAll(RegExp(r'[^\w.\-çğıöşüÇĞİÖŞÜ]+'), '_')));
}

/// Dosyayı paylaşım klasörüne yazıp paylaşım penceresini açar.
Future<void> shareFile(List<int> bytes, String name, String mime, {String? title}) async {
  final file = await shareTarget(name);
  await file.writeAsBytes(bytes);
  await SharePlus.instance.share(ShareParams(files: [XFile(file.path, mimeType: mime)], title: title));
}

pw.Widget _row(String a, String b, {bool strong = false}) => pw.Padding(
  padding: const pw.EdgeInsets.symmetric(vertical: 3),
  child: pw.Row(
    children: [
      pw.Expanded(child: pw.Text(a, style: pw.TextStyle(fontWeight: strong ? pw.FontWeight.bold : null))),
      pw.Text(b, style: pw.TextStyle(fontWeight: strong ? pw.FontWeight.bold : null)),
    ],
  ),
);

pw.Widget _label(String s) => pw.Padding(
  padding: const pw.EdgeInsets.only(top: 14, bottom: 4),
  child: pw.Text(s, style: const pw.TextStyle(color: _muted, fontSize: 9, letterSpacing: 1)),
);

/// Fatura görünümü (bilgi amaçlı; geçerli belge entegratör/GİB'de oluşur).
Future<Uint8List> invoicePdf(Doc d, Company seller) async {
  final doc = pw.Document(theme: await _fonts());
  pw.Widget party(String title, String name, String? taxId, String office, String address) => pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Text(title, style: const pw.TextStyle(color: _muted, fontSize: 9)),
      pw.Text(name, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12)),
      if (address.isNotEmpty) pw.Text(address),
      pw.Text('${office.isEmpty ? '' : '$office V.D. · '}${(taxId?.length ?? 0) == 11 ? 'TCKN' : 'VKN'} ${taxId ?? '-'}'),
    ],
  );
  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(36),
    build: (_) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(child: party('SATICI', seller.name, seller.taxId, seller.taxOffice, seller.address)),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text(d.type == DocType.eInvoice ? 'e-FATURA' : 'e-ARŞİV FATURA', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: _ink)),
                pw.Text('No ${d.number ?? '-'}'),
                pw.Text('Tarih ${_date(d.day)}'),
                pw.Text('Senaryo ${d.type == DocType.eInvoice ? 'TEMELFATURA' : 'EARSIVFATURA'} · Tip SATIŞ'),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 18),
        party('ALICI', d.partyName ?? '-', d.partyTaxId, d.partyTaxOffice, d.partyAddress),
        pw.SizedBox(height: 4),
        pw.Text('ETTN ${d.ettn ?? '-'}', style: const pw.TextStyle(color: _muted, fontSize: 9)),
        pw.SizedBox(height: 16),
        pw.TableHelper.fromTextArray(
          headers: ['#', 'Mal / hizmet', 'Miktar', 'Birim fiyat', 'KDV', 'Tutar'],
          data: [
            for (var i = 0; i < d.items.length; i++)
              [
                '${i + 1}',
                d.items[i].name,
                '${d.items[i].qty % 1 == 0 ? d.items[i].qty.toInt() : d.items[i].qty} ${d.items[i].unit}',
                _tl(d.items[i].price),
                '%${d.items[i].rate}',
                _tl(d.items[i].base),
              ],
          ],
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 9),
          headerDecoration: const pw.BoxDecoration(color: _ink),
          headerAlignments: {1: pw.Alignment.centerLeft},
          cellStyle: const pw.TextStyle(fontSize: 9),
          cellAlignments: {0: pw.Alignment.center, 2: pw.Alignment.centerRight, 3: pw.Alignment.centerRight, 4: pw.Alignment.center, 5: pw.Alignment.centerRight},
          border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: _line, width: 0.5)),
        ),
        pw.SizedBox(height: 12),
        pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.SizedBox(
            width: 230,
            child: pw.Column(
              children: [
                _row('Mal hizmet toplamı', _tl(d.baseTotal)),
                for (final l in d.lines) _row('Hesaplanan KDV (%${l.rate})', _tl(l.vat)),
                pw.Divider(color: _line),
                _row('Ödenecek tutar', '${_tl(r2(d.baseTotal + d.vatTotal))} TL', strong: true),
              ],
            ),
          ),
        ),
        if (d.note?.isNotEmpty == true) ...[_label('NOT'), pw.Text(d.note!)],
        pw.Spacer(),
        pw.Text(
          'Bu çıktı bilgi amaçlıdır. Fatura, mali mühürle imzalanıp entegratör ya da GİB portalı üzerinden düzenlendiğinde geçerlidir.',
          style: const pw.TextStyle(color: _muted, fontSize: 8),
        ),
      ],
    ),
  ));
  return doc.save();
}

/// Beyanname taslağı.
Future<Uint8List> returnPdf(ReturnDraft r, Company company) async {
  final doc = pw.Document(theme: await _fonts());
  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(40),
    build: (_) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(r.title, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: _ink)),
        pw.Text('${company.name} · VKN ${company.taxId}'),
        pw.Text('Dönem ${r.period} · son gün ${_date(r.due)}', style: const pw.TextStyle(color: _muted)),
        for (final s in r.sections) ...[
          _label(s.title),
          for (final row in s.rows) _row(row.label, row.amount != null ? _tl(row.amount!) : '${row.count ?? ''}', strong: row.strong),
        ],
        pw.Spacer(),
        pw.Text('Taslaktır. Müşavir kontrol edip e-Beyanname sistemiyle verir.', style: const pw.TextStyle(color: _muted, fontSize: 8)),
      ],
    ),
  ));
  return doc.save();
}

/// Aylık bordro dökümü.
Future<Uint8List> payrollPdf(List<Payslip> slips, Company company, String period) async {
  final doc = pw.Document(theme: await _fonts());
  double sum(double Function(Payslip) f) => r2(slips.fold(0.0, (a, s) => a + f(s)));
  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat.a4.landscape,
    margin: const pw.EdgeInsets.all(28),
    build: (_) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text('Ücret bordrosu · $period', style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold, color: _ink)),
        pw.Text('${company.name} · VKN ${company.taxId}'),
        pw.SizedBox(height: 12),
        pw.TableHelper.fromTextArray(
          headers: ['Ad soyad', 'Gün', 'Brüt', 'SGK işçi', 'İşsizlik', 'GV matrahı', 'GV', 'Damga', 'Net', 'İşveren SGK', 'Maliyet'],
          data: [
            for (final s in slips)
              [
                s.employee.name,
                '${s.days}',
                _tl(s.gross),
                _tl(s.employeeSgk),
                _tl(s.employeeUnemployment),
                _tl(s.taxBase),
                _tl(s.incomeTax),
                _tl(s.stamp),
                _tl(s.net),
                _tl(r2(s.employerSgk + s.employerUnemployment - s.incentive)),
                _tl(s.cost),
              ],
            [
              'Toplam',
              '',
              _tl(sum((s) => s.gross)),
              _tl(sum((s) => s.employeeSgk)),
              _tl(sum((s) => s.employeeUnemployment)),
              _tl(sum((s) => s.taxBase)),
              _tl(sum((s) => s.incomeTax)),
              _tl(sum((s) => s.stamp)),
              _tl(sum((s) => s.net)),
              _tl(sum((s) => s.employerSgk + s.employerUnemployment - s.incentive)),
              _tl(sum((s) => s.cost)),
            ],
          ],
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 8),
          headerDecoration: const pw.BoxDecoration(color: _ink),
          cellStyle: const pw.TextStyle(fontSize: 8),
          cellAlignment: pw.Alignment.centerRight,
          cellAlignments: {0: pw.Alignment.centerLeft},
          border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: _line, width: 0.5)),
        ),
        pw.Spacer(),
        pw.Text('Gelir vergisinden asgari ücret istisnası düşülmüştür. Oranlar müşavirce teyit edilmelidir.', style: const pw.TextStyle(color: _muted, fontSize: 8)),
      ],
    ),
  ));
  return doc.save();
}
