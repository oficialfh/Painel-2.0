import 'package:atv1/data/app_database.dart';
import 'package:atv1/data/cliente_repository.dart';
import 'package:atv1/data/produto_repository.dart';
import 'package:atv1/data/venda_repository.dart';
import 'package:atv1/services/sessao.dart';
import 'package:atv1/viewmodels/cliente_viewmodel.dart';
import 'package:atv1/viewmodels/venda_viewmodel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers.dart';

/// Cadastro de clientes e histórico (ajuste pedido na rodada 1 de validação).
void main() {
  late Database db;
  late ClienteViewModel vm;
  final agora = DateTime(2026, 12, 5, 15);

  setUp(() async {
    db = await abrirBancoTeste();
    vm = ClienteViewModel(ClienteRepository(db), Sessao()..iniciar(), agora: () => agora);
  });
  tearDown(() => db.close());

  test('cadastra cliente com nome e telefone opcional', () async {
    expect(await vm.salvar(nome: 'Maria Souza', telefone: '(41) 99999-0000'), isEmpty);
    expect(await vm.salvar(nome: 'João'), isEmpty);
    expect(vm.clientes.map((c) => c.nome), ['João', 'Maria Souza']);
    expect(vm.clientes.first.telefone, isNull);
  });

  test('valida nome obrigatório, telefone e conteúdo de script', () async {
    expect((await vm.salvar(nome: ''))['nome'], isNotNull);
    expect((await vm.salvar(nome: 'Ana', telefone: 'abc'))['telefone'], isNotNull);
    expect((await vm.salvar(nome: '<script>x</script>'))['nome'], isNotNull);
    expect(await db.query('cliente'), isEmpty);
  });

  test('busca por nome é parametrizada (SQL injection tratado como texto)', () async {
    await vm.salvar(nome: 'Maria Souza');
    await vm.carregar(filtro: "' OR '1'='1");
    expect(vm.clientes, isEmpty);
    await vm.carregar(filtro: 'mar');
    expect(vm.clientes.length, 1);
  });

  test('venda vinculada ao cliente aparece no histórico e no resumo', () async {
    await vm.salvar(nome: 'Maria Souza');
    final maria = vm.clientes.single;
    final produtos = ProdutoRepository(db);
    final racao = await produtos.inserir(racaoCalopsita(quantidade: 10));
    final venda = VendaViewModel(VendaRepository(db), produtos, Sessao()..iniciar(),
        agora: () => agora);

    venda.escolherCliente(maria);
    venda.definirQuantidade(racao, 2);
    venda.escolherPagamento('pix');
    final registrada = await venda.finalizar();
    expect(registrada!.nomeCliente, 'Maria Souza');

    final resumo = await vm.resumo(maria.id!);
    expect(resumo.compras, 1);
    expect(resumo.totalGasto, 5980);
    expect(resumo.ultimaCompra, agora);
    expect((await vm.historico(maria.id!)).single.valorTotal, 5980);
  });

  test('venda sem cliente continua permitida', () async {
    final produtos = ProdutoRepository(db);
    final racao = await produtos.inserir(racaoCalopsita());
    final venda = VendaViewModel(VendaRepository(db), produtos, Sessao()..iniciar(),
        agora: () => agora);
    venda.definirQuantidade(racao, 1);
    venda.escolherPagamento('dinheiro');
    expect(await venda.finalizar(), isNotNull);
    expect((await db.query('venda')).single['id_cliente'], isNull);
  });

  test('migração v1 → v2 preserva vendas existentes e cria clientes', () async {
    sqfliteFfiInit();
    final antigo = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        singleInstance: false,
        onCreate: (d, _) async {
          await d.execute('''CREATE TABLE venda (
            id_venda INTEGER PRIMARY KEY AUTOINCREMENT, data_hora TEXT NOT NULL,
            forma_pagamento TEXT NOT NULL, valor_total INTEGER NOT NULL,
            lucro_total INTEGER NOT NULL, status TEXT NOT NULL DEFAULT 'concluida')''');
          await d.insert('venda', {
            'data_hora': agora.toIso8601String(),
            'forma_pagamento': 'pix',
            'valor_total': 5980,
            'lucro_total': 1980,
          });
        },
      ),
    );

    await AppDatabase.migrar(antigo, 1, 2);

    final vendas = await antigo.query('venda');
    expect(vendas.single['valor_total'], 5980);
    expect(vendas.single.containsKey('id_cliente'), isTrue);
    expect(await antigo.query('cliente'), isEmpty);
    await antigo.close();
  });

  test('cadastro de cliente sem sessão é negado', () async {
    final semSessao = ClienteViewModel(ClienteRepository(db), Sessao());
    await expectLater(semSessao.salvar(nome: 'Ana'), throwsA(isA<AcessoNegadoException>()));
  });
}
