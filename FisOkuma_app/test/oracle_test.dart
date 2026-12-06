// Dış kaynaklardaki çözülmüş örnekler: uygulamanın hesabı bunlarla aynı çıkmalı.
// Tutarlılık testleri (mizan denk vb.) yanlış oranı yakalamaz; bu testler doğruluğu dışarıdan sınar.
// Kaynaklar (erişim 2026-12-06):
// [A] kolayik.com/blog/2026-bordro-parametreleri: asgari ücret kesintileri, işveren maliyeti (teşviksiz/2/5 puan), tavan
// [B] harbiyehukuk.com/?p=1006207 ve kolayik.com/blog/brutten-nete-maas-nasil-hesaplanir: 50.000 TL brüt Ocak örneği
// [C] kolayik.com/blog/bordro-ornegi-ve-hazirlanisi: 40.000 TL brüt Ocak gelir vergisi
// [D] muhasebetr.com (Koray, KDV mahsup örnekleri): devreden/indirilecek/hesaplanan KDV
// Gerçek müşavir örnekleri geldiğinde buraya eklenmeli.
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/domain/models/document.dart';
import 'package:mizan/domain/models/employee.dart';
import 'package:mizan/domain/payroll.dart';
import 'package:mizan/domain/reports.dart';

Payslip jan(double gross, {Incentive incentive = Incentive.none}) =>
    payslip(Employee(id: 'e', companyId: 'c', name: 'A', gross: gross, start: DateTime(2026, 1, 1), incentive: incentive), 2026, 1)!;

void main() {
  group('bordro 2026', () {
    test('[A] asgari ücret: kesintiler ve net', () {
      final s = jan(33030);
      expect(s.employeeSgk, 4624.20);
      expect(s.employeeUnemployment, 330.30);
      expect(s.incomeTax, 0);
      expect(s.stamp, 0);
      expect(s.net, 28075.50);
    });

    test('[A] asgari ücret: işveren maliyeti teşviksiz, 2 puan, 5 puan (imalat)', () {
      expect(jan(33030).employerSgk, 7184.03);
      expect(jan(33030).employerUnemployment, 660.60);
      expect(jan(33030).cost, 40874.63);
      expect(jan(33030, incentive: Incentive.standard).cost, 40214.03);
      expect(jan(33030, incentive: Incentive.manufacturing).cost, 39223.13);
    });

    test('[B] 50.000 TL brüt, Ocak', () {
      final s = jan(50000);
      expect(s.employeeSgk, 7000);
      expect(s.employeeUnemployment, 500);
      expect(s.incomeTax, 2163.67);
      expect(s.stamp, 128.80);
      expect(s.net, 40207.53);
    });

    test('[C] 40.000 TL brüt, Ocak gelir vergisi', () {
      expect(jan(40000).incomeTax, 888.67);
    });

    test('[A] SGK tavanı 297.270 TL: üstü prime girmez', () {
      expect(jan(400000).sgkBase, 297270);
      expect(jan(400000).employeeSgk, 41617.80);
    });
  });

  group('KDV', () {
    Doc d(Direction dir, DateTime at, double vat) => Doc(
      companyId: 'c', partyTaxId: '1234567890', date: at, total: vat * 6, payment: Payment.bank, createdAt: at,
      direction: dir, status: DocStatus.approved, lines: [VatLine(rate: 20, base: vat * 5, vat: vat)],
    );

    test('[D] önceki aydan devreden 20.000, indirilecek 10.000, hesaplanan 60.000: ödenecek 30.000', () {
      final docs = [
        d(Direction.purchase, DateTime(2026, 2, 10), 20000),
        d(Direction.purchase, DateTime(2026, 3, 10), 10000),
        d(Direction.sale, DateTime(2026, 3, 20), 60000),
      ];
      final m = vatMonths(docs, DateTime(2026, 3)).last;
      expect(m.carryIn, 20000);
      expect(m.deductible, 10000);
      expect(m.calculatedTotal, 60000);
      expect(m.payable, 30000);
    });

    test('[D] indirilecek 700.000, hesaplanan 600.000: sonraki aya devreden 100.000', () {
      final docs = [d(Direction.purchase, DateTime(2026, 3, 5), 700000), d(Direction.sale, DateTime(2026, 3, 6), 600000)];
      final m = vatMonths(docs, DateTime(2026, 3)).last;
      expect(m.payable, 0);
      expect(m.carryOut, 100000);
    });
  });
}
