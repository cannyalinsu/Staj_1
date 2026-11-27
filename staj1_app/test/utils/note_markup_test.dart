import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staj1_app/ui/features/note_editor/views/markup_text.dart';
import 'package:staj1_app/utils/note_markup.dart';

void main() {
  test('işaretler düz metinden temizlenir', () {
    expect(
      stripMarkup('# Fizik\n- **Newton** yasaları\nçok *önemli*'),
      'Fizik\n• Newton yasaları\nçok önemli',
    );
  });

  test('seçili metin kalın yapılır', () {
    final c = MarkupTextController()
      ..text = 'merhaba dünya'
      ..selection = const TextSelection(baseOffset: 8, extentOffset: 13);
    c.wrapSelection('**');
    expect(c.text, 'merhaba **dünya**');
  });

  test('satır başlığa çevrilir, tekrar basınca geri döner', () {
    final c = MarkupTextController()
      ..text = 'bir\niki'
      ..selection = const TextSelection.collapsed(offset: 6);
    c.toggleLinePrefix(headingPrefix);
    expect(c.text, 'bir\n# iki');
    c.toggleLinePrefix(headingPrefix);
    expect(c.text, 'bir\niki');
  });

  test('madde satırında Enter yeni madde açar, boş maddede listeyi bitirir', () {
    final f = ListContinuationFormatter();
    var v = f.formatEditUpdate(
      const TextEditingValue(
        text: '- elma',
        selection: TextSelection.collapsed(offset: 6),
      ),
      const TextEditingValue(
        text: '- elma\n',
        selection: TextSelection.collapsed(offset: 7),
      ),
    );
    expect(v.text, '- elma\n- ');

    v = f.formatEditUpdate(
      v,
      TextEditingValue(
        text: '${v.text}\n',
        selection: TextSelection.collapsed(offset: v.text.length + 1),
      ),
    );
    expect(v.text, '- elma\n');
  });
}
