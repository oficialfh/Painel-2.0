import 'package:atv1/data/app_database.dart';
import 'package:atv1/models/produto.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Abre um banco SQLite em memória com o mesmo esquema do app.
Future<Database> abrirBancoTeste() async {
  sqfliteFfiInit();
  return databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: AppDatabase.versao,
      onConfigure: AppDatabase.configurar,
      onCreate: (db, _) => AppDatabase.criarTabelas(db),
      singleInstance: false,
    ),
  );
}

Produto racaoCalopsita({int quantidade = 10, int minimo = 8}) => Produto(
      nome: 'Ração para calopsita 1 kg',
      categoria: 'racao',
      unidade: 'un',
      precoCusto: 2000,
      precoVenda: 2990,
      quantidade: quantidade,
      estoqueMinimo: minimo,
    );

Produto alpiste({int quantidade = 2}) => Produto(
      nome: 'Alpiste 500 g',
      categoria: 'semente',
      unidade: 'un',
      precoCusto: 500,
      precoVenda: 850,
      quantidade: quantidade,
      estoqueMinimo: 10,
    );

Produto vermifugo(DateTime validade) => Produto(
      nome: 'Vermífugo aves 20 ml',
      categoria: 'veterinario',
      unidade: 'un',
      precoCusto: 1500,
      precoVenda: 2400,
      quantidade: 6,
      estoqueMinimo: 2,
      dataValidade: validade,
    );
