// Gerçek fiş fotoğraflarının cihazda ML Kit'ten çıkan ham metni (integration_test/real_scan_test.dart, satır birleştirme sonrası).
// Fotoğraflar: Wikimedia Commons, Category:Receipts_of_Turkey, CC BY-SA 4.0 (otopark: Cobija; Media Markt: Satirdan kahraman).
// Üretilmiş fişlerde çıkmayan hatalar: çizgili sıfırın 8/9 okunması, nokta vuruşlu baskıda virgülün ":" okunması, etiketlerin hiç okunmaması.
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/domain/models/document.dart';
import 'package:mizan/domain/receipt_parser.dart';

const otopark = '''
5AIMSUN SPOR KUL.DER.IKT.
İSLTMESi.NERKEZ :SANSUN
SPOR.KUL.TES.CANIK/SAM.
SUBE :FUARIEI OTO.ALANI
İLKADIM SAMSUN
19 MAYIS VD:7420442321
TARIH: 98/82/2816
SAAT : 14:58
FiŞ NO: B047
0TOPARK HIZ %18 *4,98
KDŲ *8,61
TOP *4,98
NAKİT *4,09
KASIYER: SAMSUN SPOR
Z NO:0964 EKÜ NO:8002
ME RG 11824327''';

const mediamarkt = '''
MedloMark
Media Markt Izmir Balçova
ret Ltd. Si
Media Markt Turkev Bahcelerarası Mah. Mithatpaşa Cad, AALIYE BAKANLIE
No: 1442 Balcova/zmir
Marmara Kur. V.D. 6130636884
Mersis No: 4375873166221768
Ticaret Sicil No: 616001 TCKN/KN:11111111111
www.mediamarkt.comn.tr rlcaresl Baskanl 33
35/35
Tiürk i ya
E-Arsiy Fatura
Tar ihs 25.03.2012
Sant: 13:18+ 22
Fatura Tini : Sat !
Sistem no: 17313 Kngn No 204
Knsiver 7154 Cakmere Mnãnzn: TO12
3370.1097741 A6 KARLOL ARI
HAM.30593 PATCWR.C 12 15:99
2:44
15.99
Digr: KART GPRS ODENESI 15:99
2,44
Net nnl deigri: 13:95
Y/Dnhes TL Dnkgarndnuz Kr
irsnliyg ygripe ggfar.
Not : lade işlemleriniz için Fatura ile birlikte
Kredi Kartı Slibinizi de yanınızda bulundurunuz.
HSBC BANK A.Ş. TL KÜRESEL BANKACILIK MERKEZİ TR340012300888100338528200''';

void main() {
  test('otopark: çizgili sıfır 8/9 okunmuş, tutarlar KDV ile onarılır', () {
    final r = parseReceipt(otopark);
    expect(r.partyTaxId, '7420442321');
    expect(r.date, DateTime(2016, 2, 8));
    expect(r.total, 4.00);
    expect(r.lines.map((l) => [l.rate, l.base, l.vat]), [
      [18, 3.39, 0.61],
    ]);
    expect(r.payment, Payment.cash);
    expect(r.zNo, '0964');
    expect(r.uncertain, containsAll(['date', 'total'])); // onarılan değeri kullanıcı görsün
  });

  test('Media Markt: etiket okunmamış, virgül ":" okunmuş; toplam ödeme satırından, oran KDV tutarından', () {
    final r = parseReceipt(mediamarkt);
    expect(r.partyTaxId, '6130636884');
    expect(r.total, 15.99);
    expect(r.lines.map((l) => [l.rate, l.base, l.vat]), [
      [18, 13.55, 2.44],
    ]);
    expect(r.payment, Payment.card);
    expect(r.uncertain, containsAll(['total', 'lines']));
    // Yıl 2018 iken 2012 okunuyor: geçerli bir tarih olduğu için onarılamaz, kullanıcı fotoğrafla karşılaştırır.
  });

  test('saat tutar sanılmaz, geçerli değerler onarılmaz', () {
    final r = parseReceipt('ABC MARKET\nV.D. 7420442321\nTARIH: 08/12/2026\nSAAT : 14:58\nEKMEK %1 *18,00\nTOPKDV *0,18\nTOPLAM *18,00\nNAKIT *20,00');
    expect(r.date, DateTime(2026, 12, 8));
    expect(r.total, 18.00);
    expect(r.lines.single.rate, 1);
    expect(r.uncertain, isNot(contains('total')));
  });

  // Bağımsız incelemenin bulduğu yanlış onarım riskleri.
  test('tek haneli saat tutar sayılmaz, oran tahminine girmez', () {
    final r = parseReceipt('ABC MARKET\nTARIH 08/12/2026 SAAT 9:05\nPOSET 1 AD 0,10\nKART *10,00');
    expect(r.total, 10.00);
    expect(r.lines, isEmpty); // 9:05 ve kalem satırındaki 0,10 KDV tutarı sayılmaz
  });

  test('oranlı KDV satırları toplam KDV sayılmaz', () {
    final r = parseReceipt('ABC MARKET\nEKMEK %8 *10,80\nSU %18 *4,00\nKDV*8 0,80\nKDV*18 0,61\nTOP *14,80');
    expect(r.total, 14.80);
    expect(r.lines.map((l) => l.vat), [0.80, 0.61]);
    expect(r.uncertain, isNot(contains('lines'))); // son satırın 0,61'i toplam KDV sanılırsa satırlar şüpheli görünür
  });

  test('"TOP 3 AD" adet satırı toplamı ezmez', () {
    final r = parseReceipt('ABC MARKET\nURUN %20 *120,00\nTOPLAM *120,00\nTOP 3 AD 45,00');
    expect(r.total, 120.00);
  });

  test('para üstü OCR ile bozulsa da nakit tutarı toplam sayılmaz', () {
    final r = parseReceipt('ABC MARKET\nNAKIT *200,00\nPARA UST0 *20,00');
    expect(r.total, isNull);
  });
}
