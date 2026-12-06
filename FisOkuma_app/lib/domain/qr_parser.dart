import 'dart:convert';

import 'models/document.dart';
import 'money.dart';
import 'read_result.dart';
import 'tax_ids.dart';

/// GİB e-belge karekodu (JSON). Karekod değilse null.
ReadResult? parseQr(String raw) {
  final text = raw.trim();
  if (!text.startsWith('{')) return null;
  Map<String, dynamic> json;
  try {
    json = jsonDecode(text) as Map<String, dynamic>;
  } catch (_) {
    return null;
  }
  // Anahtarları sadeleştir: "hesaplanankdv (8)" -> "hesaplanankdv(8)".
  final m = <String, String>{
    for (final e in json.entries)
      e.key.toLowerCase().replaceAll(' ', ''): '${e.value}'.trim(),
  };
  if (!m.containsKey('vkntckn') && !m.containsKey('ettn')) return null;

  double? amount(String k) => m[k] == null ? null : double.tryParse(m[k]!.replaceAll(',', '.'));

  final uncertain = <String>{'seller'}; // ünvan karekodda yok
  final senaryo = (m['senaryo'] ?? '').toUpperCase();
  final isSmm = m.containsKey('brutucret');

  final DocType type;
  if (isSmm) {
    type = DocType.freelance;
  } else if (senaryo.contains('EARSIV')) {
    type = DocType.eArchive;
  } else {
    type = DocType.eInvoice;
  }

  final lines = <VatLine>[];
  if (isSmm) {
    final gross = amount('brutucret');
    final vat = amount('kdvtutari') ?? amount('tahsilkdv');
    if (gross != null) {
      lines.add(VatLine(rate: vat == null || gross == 0 ? 20 : (vat / gross * 100).round(), base: gross, vat: vat ?? 0));
    }
  } else {
    final rateKey = RegExp(r'^kdvmatrah\((\d+)\)$');
    for (final k in m.keys) {
      final match = rateKey.firstMatch(k);
      if (match == null) continue;
      final rate = int.parse(match.group(1)!);
      final base = amount(k) ?? 0;
      final vat = amount('hesaplanankdv($rate)') ?? r2(base * rate / 100);
      if (base == 0 && vat == 0) continue;
      lines.add(VatLine(rate: rate, base: base, vat: vat));
    }
    lines.sort((a, b) => a.rate.compareTo(b.rate));
  }

  final seller = m['vkntckn'];
  if (seller == null || !isValidTaxId(seller)) uncertain.add('taxId');

  final date = DateTime.tryParse(m['tarih'] ?? '');
  if (date == null) uncertain.add('date');

  final total = isSmm ? (amount('tahsilat') ?? amount('netucret')) : (amount('odenecek') ?? amount('vergidahil'));
  if (total == null) uncertain.add('total');

  return ReadResult(
    type: type,
    source: DocSource.qr,
    sellerTaxId: seller,
    buyerTaxId: m['avkntckn'],
    number: m['no'],
    ettn: m['ettn'],
    date: date,
    lines: lines,
    total: total,
    category: isSmm ? Category.service : null,
    uncertain: uncertain,
  );
}
