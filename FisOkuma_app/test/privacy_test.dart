import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/data/services/auth_service.dart';
import 'package:mizan/domain/privacy_text.dart';
import 'package:mizan/ui/core/themes/app_theme.dart';
import 'package:mizan/ui/features/start/views/auth_screen.dart';
import 'package:provider/provider.dart';

String get all => privacySections.map((s) => '${s.$1}\n${s.$2}').join('\n').toLowerCase();

void main() {
  group('aydınlatma metni KVKK 10. maddedeki bilgileri içerir', () {
    for (final (what, words) in [
      ('veri sorumlusunun kimliği', ['veri sorumlusu']),
      ('işleme amaçları', ['amaç']),
      ('kimlere aktarılabileceği ve yurt dışı aktarım', ['aktar', 'yurt dışı', 'abd']),
      ('toplama yöntemi ve hukuki sebep', ['toplama yöntemi', 'hukuki sebep', '5. madde']),
      ('11. maddedeki haklar', ['11. madde', 'öğrenme', 'düzeltilmesini', 'silinmesini', 'itiraz']),
      ('saklama süresi (VUK)', ['saklama', '5 yıl']),
      ('başkalarına ait veriler (personel, karşı taraf)', ['personel', 'tckn']),
    ]) {
      test(what, () {
        for (final w in words) {
          expect(all, contains(w), reason: '"$w" geçmeli');
        }
      });
    }
  });

  test('yayın kapısı: doldurulacak alan kalmadı (şirket bilgisi, avukat onayı)', () {
    expect(all, isNot(contains('[')), reason: 'köşeli parantezli alanları doldur');
  }, skip: 'Şirket unvanı, adres ve başvuru e-postası bekleniyor; avukat onayından sonra açılacak');

  testWidgets('hesap açarken aydınlatma metni onaylanmadan devam edilmez', (t) async {
    await t.pumpWidget(Provider<AuthService?>.value(
      value: null,
      child: MaterialApp(theme: AppTheme.light(), home: const AuthScreen()),
    ));
    await t.tap(find.text('Hesabım yok, aç'));
    await t.pump();
    await t.enterText(find.byType(TextField).first, 'Ayşe Yılmaz');
    await t.tap(find.text('Hesap aç').last);
    await t.pump();
    expect(t.takeException(), isNull, reason: 'onaysız istek gönderilmemeli');
    expect(find.text('Aydınlatma metnini oku ve onayla.'), findsOneWidget);
  });
}
