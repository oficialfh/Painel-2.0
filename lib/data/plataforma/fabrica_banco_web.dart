import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

/// Web: SQLite compilado para WebAssembly (sqlite3.wasm + sqflite_sw.js),
/// com os dados persistidos no IndexedDB do navegador.
void configurarFabricaBanco() {
  databaseFactory = databaseFactoryFfiWeb;
}

const bool plataformaWeb = true;
