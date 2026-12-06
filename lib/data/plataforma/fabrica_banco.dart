// Seleciona a implementação do SQLite conforme a plataforma:
// - Android/iOS: sqflite nativo (arquivo no aparelho)
// - Web: SQLite em WebAssembly com dados no armazenamento do navegador
export 'fabrica_banco_io.dart'
    if (dart.library.js_interop) 'fabrica_banco_web.dart';
