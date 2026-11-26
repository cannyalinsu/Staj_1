import 'package:flutter_test/flutter_test.dart';
import 'package:staj1_app/utils/date_format.dart';
import 'package:staj1_app/utils/search_text.dart';

void main() {
  group('formatNoteDate', () {
    final now = DateTime(2026, 11, 26, 18);

    test('bugünse saat gösterir', () {
      expect(formatNoteDate(DateTime(2026, 11, 26, 9, 5), now: now), '09:05');
    });

    test('bu yılsa gün ve ay gösterir', () {
      expect(formatNoteDate(DateTime(2026, 2, 3), now: now), '3 Şub');
    });

    test('geçen yıllardaysa yılı da gösterir', () {
      expect(formatNoteDate(DateTime(2025, 12, 31), now: now), '31 Ara 2025');
    });
  });

  test('normalizeForSearch Türkçe I/İ/ı harflerini eşitler', () {
    expect(normalizeForSearch('IŞIK İzmir'), 'işik izmir');
    expect(normalizeForSearch('ışık'), normalizeForSearch('IŞIK'));
  });
}
