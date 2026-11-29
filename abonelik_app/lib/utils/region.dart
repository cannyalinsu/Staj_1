/// Saat diliminden ülke tahmini. Konum izni gerektirmez: Android saat
/// dilimini ağdan/konumdan kendisi ayarlar, uygulama sadece adını okur.
String? regionForTimeZone(String zone) => _zones[zone];

/// Bölgenin dili; listede yoksa `null` (telefonun dili kullanılır).
String? languageForRegion(String? region) => switch (region) {
  'TR' => 'tr',
  'DE' || 'AT' || 'CH' || 'LI' => 'de',
  _ => null,
};

const _zones = {
  'Europe/Istanbul': 'TR',
  'Asia/Istanbul': 'TR',
  'Turkey': 'TR',
  'Europe/Berlin': 'DE',
  'Europe/Busingen': 'DE',
  'Europe/Vienna': 'AT',
  'Europe/Zurich': 'CH',
  'Europe/Vaduz': 'LI',
  'Europe/London': 'GB',
  'Europe/Warsaw': 'PL',
  'Europe/Stockholm': 'SE',
  'Europe/Oslo': 'NO',
  'Europe/Copenhagen': 'DK',
  'Europe/Prague': 'CZ',
  'Europe/Budapest': 'HU',
  'Europe/Bucharest': 'RO',
  'America/New_York': 'US',
  'America/Chicago': 'US',
  'America/Denver': 'US',
  'America/Phoenix': 'US',
  'America/Los_Angeles': 'US',
  'America/Anchorage': 'US',
  'Pacific/Honolulu': 'US',
};
