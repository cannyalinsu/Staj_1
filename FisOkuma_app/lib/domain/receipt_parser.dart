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
/// Satırın tamamı "etiket *tutar" (adet, oran gibi başka sayı yok).
final _kdvOnly = RegExp(r'^KD\S\s*\*?\s*[\d.,]*[.,]\d{2}$');
final _topOnly = RegExp(r'^TOP\s*\*?\s*[\d.,]*[.,]\d{2}$');
final _amountOnly = RegExp(r'^\*?\s*[\d.,]*[.,]\d{2}$');
final _rateItem = RegExp(r'%\s*(\d{1,2})\s*\*?\s*(\d{1,3}(?:[.,]\d{3})*[.,]\d{2}|\d+[.,]\d{2})');
final _taxId = RegExp(r'(?<!\d)(\d{10,11})(?!\d)');

/// Tutar biçimindeki parçalarda OCR'ın 0 yerine okuduğu O harfini düzeltir ("*32O,00" → "*320,00").
final _ocrAmount = RegExp(r'(?<![A-Z])[0-9O][0-9O.,]*[.,][0-9O]{2}(?![0-9A-Z])');
/// OCR bazen ondalık ayırıcıdan sonra boşluk koyar ("*2.169, 15" → "*2.169,15").
final _splitDecimal = RegExp(r'(\d[.,])\s+(\d{2})(?!\d)');
/// Nokta vuruşlu baskıda virgül ":" okunur ("15:99"); saat olamayan değer tutardır ("14:58" saat kalır).
final _colonAmount = RegExp(r'(?<![\d:])(\d{1,3}):(\d{2})(?![\d:])');
String _colon(Match m) {
  final h = m[1]!, min = int.parse(m[2]!);
  return h.length == 2 && int.parse(h) < 24 && min < 60 ? m[0]! : '$h,${m[2]}';
}

String _fixDigits(String l) => (l.contains('SAAT') || _date.hasMatch(l) ? l : l.replaceAllMapped(_colonAmount, _colon))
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

/// Fişte görülebilen KDV oranları (8 ve 18 eski fişler için).
const _rates = [1, 8, 10, 18, 20];

/// Çizgili sıfırlı (Ø) yazıcıların sıfırını OCR 8 ya da 9 okur. Bir sayının 8/9 hanelerinden
/// bazıları 0 yapılarak elde edilen adaylar, değişen hane sayısıyla.
Iterable<(String, int)> _zeroVariants(String s) sync* {
  final at = [for (var i = 0; i < s.length; i++) if (s[i] == '8' || s[i] == '9') i];
  if (at.length > 6) {
    yield (s, 0);
    return;
  }
  for (var mask = 0; mask < 1 << at.length; mask++) {
    final c = s.split('');
    var n = 0;
    for (var k = 0; k < at.length; k++) {
      if (mask & (1 << k) != 0) {
        c[at[k]] = '0';
        n++;
      }
    }
    yield (c.join(), n);
  }
}

/// Geçersiz okunan tarih parçasını onarır: en az hane değiştiren tek geçerli aday. (değer, onarıldı mı)
(int, bool)? _datePart(String s, bool Function(int) ok) {
  if (ok(int.parse(s))) return (int.parse(s), false);
  final hits = _zeroVariants(s).where((v) => ok(int.parse(v.$1))).toList();
  if (hits.isEmpty) return null;
  final best = hits.map((v) => v.$2).reduce((a, b) => a < b ? a : b);
  final top = hits.where((v) => v.$2 == best).toList();
  return top.length == 1 ? (int.parse(top.single.$1), true) : null;
}

int _cents(double v) => (v * 100).round();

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
    final d = _datePart(dm.group(1)!, (v) => v >= 1 && v <= 31);
    final mo = _datePart(dm.group(2)!, (v) => v >= 1 && v <= 12);
    final y = _datePart(dm.group(3)!, (v) => v >= 2000 && v <= DateTime.now().year + 1);
    if (d != null && mo != null && y != null) {
      date = DateTime(y.$1, mo.$1, d.$1);
      if (d.$2 || mo.$2 || y.$2) uncertain.add('date');
    }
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
    } else if (_kdvOnly.hasMatch(l)) {
      topKdv = _lastAmount(l) ?? topKdv; // "KDV *0,61" (OCR V'yi U/Ų da okur)
    } else if (compact.startsWith('TOPLAM') || compact.startsWith('GENELTOPLAM') || _topOnly.hasMatch(l)) {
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

  // Tek oranlı fişte satır tutarı ile KDV tutmuyorsa çizgili sıfır (8/9 → 0) adaylarını dene; KDV'yle tam tutan tek aday alınır.
  if (vatLines.length == 1 && topKdv != null && !near(vatLines.single.vat, topKdv, tol: 0.02)) {
    final rate = vatLines.single.rate;
    final hits = <(double, double)>{
      for (final g in _zeroVariants(vatLines.single.gross.toStringAsFixed(2)))
        for (final v in _zeroVariants(topKdv.toStringAsFixed(2)))
          if (_cents(double.parse(g.$1) * rate / (100 + rate)) == _cents(double.parse(v.$1))) (double.parse(g.$1), double.parse(v.$1)),
    };
    if (hits.length == 1) {
      final (g, v) = hits.single;
      vatLines = [VatLine.fromGross(rate, g)];
      topKdv = v;
      if (total != null && _zeroVariants(total.toStringAsFixed(2)).any((t) => double.parse(t.$1) == g)) total = g;
      uncertain.add('total');
    }
  }

  // Toplam etiketi okunamadıysa ödeme satırındaki tutar (nakitte para üstü varsa alınmaz).
  if (total == null && vatLines.isEmpty) {
    for (final l in lines) {
      final cash = l.contains('NAKIT');
      if (!(l.contains('KART') || l.contains('KREDI') || cash) || (cash && RegExp(r'PARA\s*UST|USTU').hasMatch(all))) continue;
      final a = _lastAmount(l);
      if (a != null) {
        total = a;
        uncertain.add('total');
        break;
      }
    }
  }

  // Kalem ve KDV etiketi yoksa oranı, KDV tutarından bul (tek oran tutmalı). Aday yalnız tek başına duran
  // (etiketi okunamamış sütun) ya da KDV yazan satırdaki tutar; kalem satırındaki birim fiyat sayılmaz.
  if (vatLines.isEmpty && total != null && topKdv == null) {
    final amounts = {
      for (final l in lines)
        if (_amountOnly.hasMatch(l) || l.contains('KDV'))
          for (final m in _amount.allMatches(l))
            if (parseAmount(m.group(1)!) case final a?) _cents(a),
    };
    final fit = [for (final r in _rates) if (_cents(total * r / (100 + r)) case final v when v > 0 && amounts.contains(v)) r];
    if (fit.length == 1) {
      vatLines = [VatLine.fromGross(fit.single, total)];
      uncertain.add('lines');
    }
  }

  // Kalem yoksa TOPKDV'den tek oranı tahmin et.
  if (vatLines.isEmpty && total != null && topKdv != null && total > topKdv) {
    final rate = topKdv / (total - topKdv) * 100;
    for (final r in _rates) {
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
