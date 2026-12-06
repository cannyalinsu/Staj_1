// Web'de sqflite, tarayıcıdaki SQLite (wasm) ile çalışır; web/sqlite3.wasm ve web/sqflite_sw.js
// `dart run sqflite_common_ffi_web:setup` ile üretildi.
export 'db_setup_web.dart' if (dart.library.io) 'db_setup_io.dart';
