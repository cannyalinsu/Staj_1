import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../utils/note_markup.dart';
import '../../domain/models/note.dart';
import 'image_storage_service.dart';

/// Bir notu paylaşılabilir PDF dosyasına çevirir: başlık, tarih, yazı,
/// yapılacaklar, etiketler ve fotoğraflar.
///
/// El yazısı ve ekli PDF bu dosyaya girmez (ekli PDF ayrıca paylaşılabilir).
class NoteExportService {
  NoteExportService({required this._images});

  final ImageStorageService _images;

  /// PDF'in varsayılan yazı tipinde Türkçe harfler (ş, ğ, ı) yok; bu yüzden
  /// telefonun kendi yazı tiplerinden biri kullanılır.
  static const _fontCandidates = [
    '/system/fonts/NotoSerif-Regular.ttf',
    '/system/fonts/Roboto-Regular.ttf',
    '/system/fonts/DroidSans.ttf',
  ];
  static const _boldCandidates = [
    '/system/fonts/NotoSerif-Bold.ttf',
    '/system/fonts/Roboto-Bold.ttf',
    '/system/fonts/DroidSans-Bold.ttf',
  ];

  Future<pw.Font?> _loadFont(List<String> paths) async {
    for (final path in paths) {
      final file = File(path);
      try {
        if (await file.exists()) {
          final bytes = await file.readAsBytes();
          return pw.Font.ttf(ByteData.sublistView(bytes));
        }
      } catch (_) {
        // Okunamayan / desteklenmeyen yazı tipi: sıradakini dene.
      }
    }
    return null;
  }

  Future<File> exportPdf(Note note, Directory directory) async {
    final regular = await _loadFont(_fontCandidates);
    final bold = await _loadFont(_boldCandidates) ?? regular;
    final theme = regular == null
        ? null
        : pw.ThemeData.withFont(base: regular, bold: bold);

    final images = <pw.MemoryImage>[];
    for (final name in note.images) {
      final file = _images.file(name);
      if (await file.exists()) {
        images.add(pw.MemoryImage(await file.readAsBytes()));
      }
    }

    final title = note.title.trim();
    final doc = pw.Document(theme: theme, title: title.isEmpty ? 'Not' : title);
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(40),
        build: (context) => [
          if (title.isNotEmpty)
            pw.Text(
              title,
              style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold),
            ),
          pw.SizedBox(height: 4),
          pw.Text(
            _date(note.updatedAt),
            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
          ),
          if (note.tags.isNotEmpty) ...[
            pw.SizedBox(height: 4),
            pw.Text(
              note.tags.map((t) => '#$t').join('  '),
              style: const pw.TextStyle(fontSize: 10, color: PdfColors.brown),
            ),
          ],
          pw.SizedBox(height: 16),
          if (stripMarkup(note.content).trim().isNotEmpty)
            pw.Paragraph(
              text: stripMarkup(note.content).trim(),
              style: const pw.TextStyle(fontSize: 12, lineSpacing: 3),
            ),
          if (note.checklist.isNotEmpty) ...[
            pw.SizedBox(height: 8),
            for (final item in note.checklist)
              if (item.text.trim().isNotEmpty)
                pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 4),
                  child: pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Container(
                        width: 10,
                        height: 10,
                        margin: const pw.EdgeInsets.only(top: 2, right: 8),
                        decoration: pw.BoxDecoration(
                          border: pw.Border.all(width: 1),
                          color: item.done ? PdfColors.grey600 : null,
                        ),
                      ),
                      pw.Expanded(
                        child: pw.Text(
                          item.text.trim(),
                          style: pw.TextStyle(
                            fontSize: 12,
                            decoration: item.done
                                ? pw.TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
          ],
          for (final image in images) ...[
            pw.SizedBox(height: 12),
            pw.Center(
              child: pw.ConstrainedBox(
                constraints: const pw.BoxConstraints(maxHeight: 360),
                child: pw.Image(image, fit: pw.BoxFit.contain),
              ),
            ),
          ],
        ],
      ),
    );

    final safe = (title.isEmpty ? 'not' : title)
        .replaceAll(RegExp(r'[\\/:*?"<>|\n\r]'), '')
        .trim();
    final name = safe.length > 60 ? safe.substring(0, 60) : safe;
    final out = File(p.join(directory.path, '${name.isEmpty ? 'not' : name}.pdf'));
    await out.writeAsBytes(await doc.save());
    return out;
  }

  static String _date(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}.${two(d.month)}.${d.year} ${two(d.hour)}:${two(d.minute)}';
  }
}
