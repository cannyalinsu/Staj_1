import 'models/document.dart';
import 'money.dart';
import 'read_result.dart';
import 'tax_ids.dart';

/// Eşleştirme için Türkçe harfleri sadeleştirip büyütür.
String fold(String s) {
  const map = {'İ': 'I', 'ı': 'i', 'Ş': 'S', 'ş': 's', 'Ğ': 'G', 'ğ': 'g', 'Ü': 'U', 'ü': 'u', 'Ö': 'O', 'ö': 'o', 'Ç': 'C', 'ç': 'c'};
  final b = StringBuffer();
  for (final r in s.runes) {
    final c = String.fromCharCode(r);
    b.write(map[c] ?? c);
  }
  return b.toString().toUpperCase();
}

final _amount = RegExp(r'\*?\s*(\d{1,3}(?:[.,]\d{3})*[.,]\d{2}|\d+[.,]\d{2})(?!\d)');
final _date = RegExp(r'(\d{2})[./-](\d{2})[./-](\d{4})');
final _fisNo = RegExp(r'FIS\s*N[O0]\s*[:.]?\s*(\d+)');
final _zNo = RegExp(r'Z\s*N[O0]\s*[:.]?\s*(\d+)');
final _rateItem = RegExp(r'%\s*(\d{1,2})\s*\*?\s*(\d{1,3}(?:[.,]\d{3})*[.,]\d{2}|\d+[.,]\d{2})');
final _taxId = RegExp(r'(?<!\d)(\d{10,11})(?!\d)');

/// Tutar biçimindeki parçalarda OCR'ın 0 yerine okuduğu O harfini düzeltir ("*32O,00" → "*320,00").
final _ocrAmount = RegExp(r'(?<![A-Z])[0-9O][0-9O.,]*[.,][0-9O]{2}(?![0-9A-Z])');
/// OCR bazen ondalık ayırıcıdan sonra boşluk koyar ("*2.169, 15" → "*2.169,15").
final _splitDecimal = RegExp(r'(\d[.,])\s+(\d{2})(?!\d)');
String _fixDigits(String l) => l
    .replaceAllMapped(_splitDecimal, (m) => '${m[1]}${m[2]}')
    .replaceAllMapped(_ocrAmount, (m) => m[0]!.contains(RegExp(r'\d')) ? m[0]!.replaceAll('O', '0') : m[0]!);

const _keywords = {
  Category.fuel: ['PETROL', 'AKARYAKIT', 'BENZIN', 'MOTORIN', 'DIZEL', 'LPG'],
  Category.transport: ['OTOPARK', 'TAKSI', 'OTOYOL', 'KOPRU'],
  Category.food: ['RESTORAN', 'LOKANTA', 'CAFE', 'KAFE', 'KEBAP', 'PIDE', 'SIMIT', 'FIRIN', 'PASTANE'],
  Category.market: ['MARKET', 'GIDA', 'BAKKAL', 'MANAV'],
  Category.office: ['KIRTASIYE', 'KITABEVI', 'OFIS', 'BILGISAYAR'],
  Category.cargo: ['KARGO', 'KURYE'],
};

const _skipName = ['TARIH', 'SAAT', 'FIS', 'V.D', 'VD.', 'VKN', 'TEL', 'CAD', 'SOK', 'MAH', 'NO:'];

/// Yazar kasa fişinin OCR metni.
ReadResult parseReceipt(String text) {
  final rawLines = text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
  final lines = rawLines.map((l) => _fixDigits(fold(l))).toList();
  final all = lines.join('\n');
  final uncertain = <String>{};

  // Satıcı: üstteki ilk anlamlı satır.
  String? seller;
  for (var i = 0; i < rawLines.length && i < 4; i++) {
    final l = lines[i];
    if (RegExp(r'[A-Z]{3,}').hasMatch(l) && !_skipName.any(l.contains)) {
      seller = rawLines[i];
      break;
    }
  }
  uncertain.add('seller'); // ünvanı her zaman kullanıcı görsün

  // VKN/TCKN: önce geçerli olanı al.
  String? taxId;
  for (final m in _taxId.allMatches(all)) {
    if (isValidTaxId(m.group(1)!)) {
      taxId = m.group(1);
      break;
    }
  }
  if (taxId == null) {
    // Kontrol hanesi tutmasa da "V.D." yanındaki numarayı göster; kullanıcı düzeltsin.
    final vd = RegExp(r'(?:V\.?\s?D\.?|VKN|VERGI)\D{0,20}(\d{10,11})(?!\d)').firstMatch(all);
    taxId = vd?.group(1);
    uncertain.add('taxId');
  }

  DateTime? date;
  final dm = _date.firstMatch(all);
  if (dm != null) {
    final d = int.parse(dm.group(1)!), mo = int.parse(dm.group(2)!), y = int.parse(dm.group(3)!);
    if (d >= 1 && d <= 31 && mo >= 1 && mo <= 12) date = DateTime(y, mo, d);
  }
  if (date == null) uncertain.add('date');

  final number = _fisNo.firstMatch(all)?.group(1);
  if (number == null) uncertain.add('number');
  final zNo = _zNo.firstMatch(all)?.group(1);

  double? total, topKdv;
  final byRate = <int, double>{};
  for (final l in lines) {
    final compact = l.replaceAll(' ', '');
    if (compact.startsWith('TOPKDV') || compact.startsWith('TOPLAMKDV')) {
      topKdv = _lastAmount(l);
    } else if (compact.startsWith('TOPLAM') || compact.startsWith('GENELTOPLAM')) {
      total = _lastAmount(l) ?? total;
    } else if (!compact.startsWith('ARATOPLAM') && !compact.startsWith('KDV')) {
      for (final m in _rateItem.allMatches(l)) {
        final rate = int.parse(m.group(1)!);
        final v = parseAmount(m.group(2)!);
        if (v != null) byRate[rate] = (byRate[rate] ?? 0) + v;
      }
    }
  }

  var vatLines = [for (final e in byRate.entries) VatLine.fromGross(e.key, r2(e.value))]..sort((a, b) => a.rate.compareTo(b.rate));

  // Kalem yoksa TOPKDV'den tek oranı tahmin et.
  if (vatLines.isEmpty && total != null && topKdv != null && total > topKdv) {
    final rate = topKdv / (total - topKdv) * 100;
    for (final r in const [1, 10, 20]) {
      if ((rate - r).abs() < 0.6) {
        vatLines = [VatLine(rate: r, base: r2(total - topKdv), vat: topKdv)];
        uncertain.add('lines');
      }
    }
  }
  if (vatLines.isEmpty) uncertain.add('lines');

  final sum = r2(vatLines.fold(0.0, (a, l) => a + l.gross));
  if (total == null) {
    if (vatLines.isNotEmpty) total = sum;
    uncertain.add('total');
  } else if (vatLines.isNotEmpty && !near(sum, total)) {
    uncertain.add('total');
  }
  if (topKdv != null && vatLines.isNotEmpty) {
    final vat = r2(vatLines.fold(0.0, (a, l) => a + l.vat));
    if (!near(vat, topKdv, tol: 0.05 * vatLines.length)) uncertain.add('lines');
  }

  Payment? payment;
  if (all.contains('KREDI') || all.contains('KART') || all.contains('BANKA KARTI')) {
    payment = Payment.card;
  } else if (all.contains('NAKIT')) {
    payment = Payment.cash;
  }

  Category? category;
  final head = fold(seller ?? '') + all;
  for (final e in _keywords.entries) {
    if (e.value.any(head.contains)) {
      category = e.key;
      break;
    }
  }

  return ReadResult(
    type: DocType.receipt,
    source: DocSource.ocr,
    partyName: seller,
    partyTaxId: taxId,
    number: number,
    zNo: zNo,
    date: date,
    lines: vatLines,
    total: total,
    payment: payment,
    category: category,
    uncertain: uncertain,
  );
}

double? _lastAmount(String line) {
  final ms = _amount.allMatches(line).toList();
  return ms.isEmpty ? null : parseAmount(ms.last.group(1)!);
}
