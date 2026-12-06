import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/data/services/auth_service.dart';

void main() {
  test('Firebase açılamazsa uygulama çökmez, bulutsuz (yerel kipte) açılır', () async {
    Object? reported;
    final r = await tryCloud<String>(() async => throw StateError('google-services.json yok'), () => 'auth', onError: (e, _) => reported = e);
    expect(r, isNull);
    expect('$reported', contains('google-services.json'));
  });

  test('Firebase açılırsa bulut hizmeti kurulur', () async {
    expect(await tryCloud<String>(() async {}, () => 'auth'), 'auth');
  });

  test('hizmet kurulurken hata olursa da yerel kip', () async {
    expect(await tryCloud<String>(() async {}, () => throw StateError('x')), isNull);
  });
}
