import 'package:atv1/data/app_database.dart';
import 'package:atv1/models/modelos.dart';
import 'package:atv1/services/auth_service.dart';
import 'package:atv1/services/loja.dart';
import 'package:atv1/services/sessao.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Parâmetros leves de hash, só para os testes rodarem rápido.
const hashTeste = ParametrosHash(memoriaKb: 64, iteracoes: 1);

/// Abre um banco SQLite em memória com o esquema atual do app.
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

/// Loja com o usuário master "admin" já logado.
Future<Loja> lojaTeste({DateTime? agora}) async {
  final db = await abrirBancoTeste();
  final relogio = agora ?? DateTime(2026, 12, 6, 10);
  final loja = Loja(db, Sessao(), parametrosHash: hashTeste, agora: () => relogio);
  await loja.auth.criarUsuario(nome: 'Anderson', login: 'admin', senha: 'senha123');
  await loja.auth.entrar('admin', 'senha123', loja.sessao);
  return loja;
}

Produto racaoGranel({double custo = 800, double venda = 1290}) => Produto(
      nome: 'Ração Golden adulto',
      categoria: 'racao',
      especie: 'caes',
      formaVenda: 'granel',
      precoCusto: custo.round(),
      precoVenda: venda.round(),
      estoqueMinimo: 5,
    );

Produto alpiste() => const Produto(
      nome: 'Alpiste 500 g',
      categoria: 'semente',
      especie: 'passaros',
      formaVenda: 'und_pct',
      precoCusto: 500,
      precoVenda: 850,
      estoqueMinimo: 10,
    );
