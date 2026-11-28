import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:subtrack/utils/money.dart';

void main() {
  setUpAll(initializeDateFormatting);

  test('tutar ayrıştırma', () {
    expect(parseMoney('12'), 1200);
    expect(parseMoney('12,5'), 1250);
    expect(parseMoney('12.50'), 1250);
    expect(parseMoney('1.299,90'), 129990);
    expect(parseMoney('1,299.90'), 129990);
    expect(parseMoney('1.299.000'), 129900000);
    expect(parseMoney(''), isNull);
    expect(parseMoney('abc'), isNull);
    expect(parseMoney('0'), isNull);
  });

  test('biçimlendirme dile göre', () {
    expect(formatMoney(1299, 'EUR', 'de'), contains('12,99'));
    expect(formatMoney(1299, 'USD', 'en'), r'$12.99');
    expect(editableMoney(1250, 'tr'), '12,50');
    expect(editableMoney(1250, 'en'), '12.50');
    expect(parseMoney(editableMoney(129990, 'de')), 129990);
  });
}
