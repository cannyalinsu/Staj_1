// Gerçek fiş fotoğraflarının cihazda ML Kit'ten çıkan ham metni (integration_test/real_scan_test.dart, satır birleştirme sonrası).
// Fotoğraflar: Wikimedia Commons, Category:Receipts_of_Turkey, CC BY-SA 4.0 (otopark: Cobija; Media Markt: Satirdan kahraman).
// Üretilmiş fişlerde çıkmayan hatalar: çizgili sıfırın 8/9 okunması, nokta vuruşlu baskıda virgülün ":" okunması, etiketlerin hiç okunmaması.
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/domain/models/document.dart';
import 'package:mizan/domain/read_result.dart';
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

  group('veri setinden çıkan biçimler', () {
    test('yabancı toplam etiketleri; ara toplam, vergi ve adet satırları toplam sayılmaz', () {
      expect(parseReceipt('A\nSUMA PTU 11,59\nSUMA PLN 61,96\nPlatnosc Gotowka 61,96').total, 61.96);
      expect(parseReceipt('A\nSUBTOTAL 67,43\nTAX 6,75\nTOTAL 74,18\nVISA 74,18').total, 74.18);
      expect(parseReceipt('A\nSumme 23.50 EUR\nSUMME MWST 1,45\nBAR GEGEBEN: 23.50 EUR').total, 23.50);
      expect(parseReceipt('A\nTOTAL: 4,82 \$\nMONTANT DU: 4,82 \$').total, 4.82);
      expect(parseReceipt('A\nTOTAL (Qty 2.00 60,00\nTOTAL 61,00\nCASH 61,00').total, 61.00);
    });

    test('etiketli toplam başka yerde geçmiyorsa işaretlenir (OCR 8.07 yerine 3.07 okumuş)', () {
      final r = parseReceipt('A\nGrandTotal: \$3.07\nChange Due: \$1.93');
      expect(r.total, 3.07);
      expect(r.uncertain, contains('total'));
      final ok = parseReceipt('A\nSumme 23.50 EUR\nBAR GEGEBEN: 23.50 EUR');
      expect(ok.uncertain, isNot(contains('total')));
    });

    test('tarih biçimleri: ISO, 2 haneli yıl, İngilizce ay adı; telefon numarası tarih sanılmaz', () {
      expect(parseReceipt('A\nTel : 05.46.41.24.18\n2021-09-23 20:27').date, DateTime(2021, 9, 23));
      final yy = parseReceipt('A\nDate : 28/01/26 Bill No. : 273');
      expect(yy.date, DateTime(2026, 1, 28));
      expect(yy.uncertain, contains('date'));
      expect(parseReceipt('A\nMonday, April 12, 2010 7:22:28 PM').date, DateTime(2010, 4, 12));
      expect(parseReceipt('A\nNOV10"21 2:52PM').date, DateTime(2021, 11, 10));
      expect(parseReceipt('A\n19 MAYIS VD:7420442321').date, isNull);
      expect(parseReceipt('A\n28.07. 2020 18:28:07 Kasa: 322').date, DateTime(2020, 7, 28)); // ayırıcıdan sonra boşluk
    });

    test('kötü okumada tarih de işaretlenir; KDV toplamdan büyükse onarılır ya da işaretlenir', () {
      final r = parseReceipt('A\nTARIH : 08/02/2016\nOTOPARK HIZ x18 *4,90\nKDV *8.61\nTOP *4.98\nNAKIT *4,00');
      expect(r.total, 4.00); // 8/9 → 0 adayları: 4,00 ve 0,61 %18 ile tutar
      expect(r.uncertain, containsAll(['total', 'date']));
    });

    // Bağımsız incelemenin bulguları.
    test('takvimde olmayan gün sessizce sonraki aya kaymaz', () {
      final r = parseReceipt('A\nTARIH 29.02.2023\nTOPLAM 45,00\nNAKIT 45,00');
      expect(r.date, isNot(DateTime(2023, 3, 1)));
      expect(r.uncertain, contains('date'));
      expect(parseReceipt('A\n2026-09-31').date, isNot(DateTime(2026, 10, 1)));
    });

    test('tarihin gün.ay kısmı toplamın ikinci geçişi sayılmaz', () {
      final r = parseReceipt('FIS\nABC MARKET\n03.07.2020 14:32\nTOPLAM 3,07');
      expect(r.total, 3.07);
      expect(r.uncertain, contains('total'));
    });

    test('MONTANT DU etiketi; yalnız ay ve yıl gün sanılmaz', () {
      expect(parseReceipt('A\nMONTANT DU 45,00\nCARTE 45,00').total, 45.00);
      expect(parseReceipt('A\nMAY 2024 KAMPANYA').date, isNull);
      expect(parseReceipt('A\nNOV1021 7:18PM').date, DateTime(2021, 11, 10));
    });
  });

  group('iki okuma karşılaştırması', () {
    // Emülatörde bulundu: c01 fişinin %100 kaliteli kopyası 10.09.2020'yi 19.09.2020 okudu, alan işaretsizdi.
    const a = 'NEUHAUSER AUGUSTINER\n19.09.2020 17:01 Bed. 2\nSumme : 23.50 EUR\nBAR GEGEBEN: 23.50 EUR';
    const b = 'NEUHAUSER AUGUSTINER\n10.09.2020 17:01 Bed. 2\nSumme : 23.50 EUR\nBAR GEGEBEN: 23.50 EUR';

    test('farklı okunan tarih kontrol et olur, değer ilk okumadan kalır', () {
      final first = parseReceipt(a);
      expect(first.uncertain, isNot(contains('date')));
      final r = crossCheck(first, parseReceipt(b));
      expect(r.uncertain, contains('date'));
      expect(r.date, DateTime(2020, 9, 19));
      expect(r.total, 23.5);
      expect(r.uncertain, isNot(contains('total')));
    });

    test('iki okuma aynıysa sonuç değişmez', () {
      final first = parseReceipt(b);
      expect(identical(crossCheck(first, parseReceipt(b)), first), isTrue);
    });
  });
}
