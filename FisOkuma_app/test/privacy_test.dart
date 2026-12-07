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

  group('sunucu kipinin aydınlatma metni', () {
    final server = serverPrivacySections.map((s) => '${s.$1}\n${s.$2}').join('\n').toLowerCase();

    test('aynı bölümler, KVKK 10. maddedeki bilgiler', () {
      expect(serverPrivacySections.map((s) => s.$1), privacySections.map((s) => s.$1));
      for (final w in ['veri sorumlusu', 'amaç', 'hukuki sebep', '11. madde', '5 yıl', 'tckn', 'yurt dışı']) {
        expect(server, contains(w), reason: '"$w" geçmeli');
      }
    });

    test('Firebase ve ABD aktarımından söz etmez; sunucuya özgü işlemeleri anlatır', () {
      for (final w in ['firebase', 'google', 'abd', 'eur3']) {
        expect(server, isNot(contains(w)), reason: '"$w" sunucu kipinde yanlış');
      }
      for (final w in ['mizan sunucusu', 'exif', 'ip adresi', 'şifre yenileme', 'görüntüsü de sunucudan silinir']) {
        expect(server, contains(w), reason: '"$w" geçmeli');
      }
      expect(privacySectionsFor(server: true), same(serverPrivacySections));
      expect(privacySectionsFor(server: false), same(privacySections));
    });
  });

  test('yayın kapısı: doldurulacak alan kalmadı (şirket bilgisi, avukat onayı)', () {
    expect(all, isNot(contains('[')), reason: 'köşeli parantezli alanları doldur');
  }, skip: 'Şirket unvanı, adres ve başvuru e-postası bekleniyor; avukat onayından sonra açılacak');

  testWidgets('hesap açarken aydınlatma metni onaylanmadan devam edilmez', (t) async {
    final auth = _RecordingAuth();
    await t.pumpWidget(Provider<AuthService?>.value(
      value: auth,
      child: MaterialApp(theme: AppTheme.light(), home: const AuthScreen()),
    ));
    await t.tap(find.text('Hesabım yok, aç'));
    await t.pump();
    await t.enterText(find.byType(TextField).first, 'Ayşe Yılmaz');
    await t.tap(find.text('Hesap aç').last);
    await t.pump();
    expect(auth.calls, isEmpty, reason: 'onaysız istek gönderilmemeli');
    expect(find.text('Aydınlatma metnini oku ve onayla.'), findsOneWidget);
  });

  testWidgets('sunucu hesabında davet kodu istenir ve kayda iletilir', (t) async {
    final auth = _RecordingAuth(needsInvite: true);
    await t.pumpWidget(Provider<AuthService?>.value(
      value: auth,
      child: MaterialApp(theme: AppTheme.light(), home: const AuthScreen()),
    ));
    expect(find.text('Şifremi unuttum'), findsNothing);
    await t.tap(find.text('Hesabım yok, aç'));
    await t.pump();
    expect(find.text('DAVET KODU'), findsOneWidget);
    await t.enterText(find.byType(TextField).at(0), 'Ayşe Yılmaz');
    await t.enterText(find.byType(TextField).at(3), 'abcdefghjk');
    await t.tap(find.text('Aydınlatma metnini okudum.'));
    await t.tap(find.text('Hesap aç').last);
    await t.pump();
    expect(auth.calls, ['register Ayşe Yılmaz ABCDEFGHJK']);
  });
}

/// Çağrıları kaydeder, her denemeyi reddeder (ekran açık kalır).
class _RecordingAuth extends AuthService {
  _RecordingAuth({this.needsInvite = false});
  final calls = <String>[];

  @override
  final bool needsInvite;
  @override
  bool get canResetPassword => !needsInvite;
  @override
  AccountUser? get user => null;
  @override
  String get dataNotice => 'not';
  @override
  String get passwordHint => 'ipucu';
  @override
  String? passwordProblem(String p) => null;
  @override
  Future<String?> signIn(String email, String password) async => (calls..add('signIn')).isEmpty ? null : 'olmadı';
  @override
  Future<String?> register(String name, String email, String password, {String invite = ''}) async =>
      (calls..add('register $name $invite')).isEmpty ? null : 'olmadı';
  @override
  Future<String?> resetPassword(String email) async => null;
  @override
  Future<void> signOut() async {}
  @override
  Future<String?> reauthenticate(String password) async => null;
  @override
  Future<String?> deleteUser() async => null;
}
