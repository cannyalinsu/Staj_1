import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:subtrack/ui/core/view_models/preferences.dart';
import 'package:subtrack/utils/region.dart';

import 'testing/fakes.dart';

void main() {
  test('saat diliminden ülke ve dil', () {
    expect(regionForTimeZone('Europe/Istanbul'), 'TR');
    expect(regionForTimeZone('Europe/Vienna'), 'AT');
    expect(regionForTimeZone('Asia/Tokyo'), isNull);
    expect(languageForRegion('TR'), 'tr');
    expect(languageForRegion('CH'), 'de');
    expect(languageForRegion('GB'), isNull);
  });

  Future<Preferences> prefs(Locale device, String? region) async {
    final p = Preferences(
      settings: FakeSettingsService(),
      deviceLocale: device,
      region: region,
    );
    await p.load();
    return p;
  }

  test('dil: bölge telefon dilinden önce gelir', () async {
    final inTurkey = await prefs(const Locale('en', 'US'), 'TR');
    expect(inTurkey.locale.languageCode, 'tr');
    expect(inTurkey.mainCurrency, 'TRY');

    final inGermany = await prefs(const Locale('en', 'US'), 'DE');
    expect(inGermany.locale.languageCode, 'de');
    expect(inGermany.mainCurrency, 'EUR');

    final inLondon = await prefs(const Locale('de', 'DE'), 'GB');
    expect(inLondon.locale.languageCode, 'de');
    expect(inLondon.mainCurrency, 'GBP');

    final unknown = await prefs(const Locale('fr', 'FR'), null);
    expect(unknown.locale.languageCode, 'en');
  });

  test('elle seçilen dil bölgeyi geçersiz kılar', () async {
    final p = await prefs(const Locale('en', 'US'), 'TR');
    await p.setLanguage('de');
    expect(p.locale.languageCode, 'de');
    await p.setLanguage(null);
    expect(p.locale.languageCode, 'tr');
  });
}
