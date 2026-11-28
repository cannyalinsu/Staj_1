import 'dart:io';

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../l10n/app_strings.dart';

/// İptal dilekçesinin içeriği.
class CancelLetter {
  const CancelLetter({
    required this.serviceName,
    required this.fullName,
    this.customerNo = '',
    this.address = '',
    required this.date,
  });

  final String serviceName;
  final String fullName;
  final String customerNo;
  final String address;
  final DateTime date;

  /// Dilekçenin satırları (PDF ve testler aynı metni kullanır).
  List<String> lines(AppStrings s) => [
    if (address.trim().isNotEmpty) ...[fullName.trim(), address.trim(), ''],
    DateFormat.yMMMMd(s.localeName).format(date),
    '',
    s.letterSubject(serviceName),
    if (customerNo.trim().isNotEmpty) s.letterCustomerLine(customerNo.trim()),
    '',
    s.letterGreeting,
    '',
    s.letterBody(serviceName),
    '',
    s.letterClosing,
    '',
    fullName.trim(),
  ];
}

/// İptal dilekçesini PDF olarak oluşturur.
class LetterService {
  /// PDF'i geçici klasöre yazar ve dosya yolunu döndürür.
  Future<String> createPdf(CancelLetter letter, AppStrings strings) async {
    // Varsayılan PDF yazı tipinde Türkçe/Almanca harfler yok; uygulamanın
    // yazı tipi gömülür.
    final data = await rootBundle.load('assets/fonts/JetBrainsMono.ttf');
    final font = pw.Font.ttf(data);
    final doc = pw.Document(title: strings.letterSubject(letter.serviceName));
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(64),
        build: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            for (final line in letter.lines(strings))
              line.isEmpty
                  ? pw.SizedBox(height: 12)
                  : pw.Text(
                      line,
                      style: pw.TextStyle(
                        font: font,
                        fontSize: 11,
                        lineSpacing: 3,
                      ),
                    ),
          ],
        ),
      ),
    );
    final dir = await getTemporaryDirectory();
    final safe = letter.serviceName.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
    final file = File(p.join(dir.path, 'iptal_$safe.pdf'));
    await file.writeAsBytes(await doc.save());
    return file.path;
  }
}
