// Telefondaki dosyalar. Web'de (müşavir paneli) yerel dosya yoktur; görseller buluttan gelir.
export 'local_files_web.dart' if (dart.library.io) 'local_files_io.dart';
