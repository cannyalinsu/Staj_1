// Fiş tarama ve okuma (ML Kit) yalnız telefonda. Web'de (müşavir paneli) tarama yok.
export 'scan_service_web.dart' if (dart.library.io) 'scan_service_io.dart';
