import 'package:flutter_test/flutter_test.dart';
import 'package:gezgin/domain/tr_text.dart';

void main() {
  test('Türkçe büyük harf', () {
    expect(trUpper('Ort. gezi'), 'ORT. GEZİ');
    expect(trUpper('Tırmanış'), 'TIRMANIŞ');
    expect(trUpper('Ekim'), 'EKİM');
  });
}
