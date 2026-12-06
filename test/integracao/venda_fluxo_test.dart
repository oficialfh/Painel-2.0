import 'package:atv1/data/caixa_repository.dart';
import 'package:atv1/data/produto_repository.dart';
import 'package:atv1/data/venda_repository.dart';
import 'package:atv1/services/sessao.dart';
import 'package:atv1/viewmodels/estoque_viewmodel.dart';
import 'package:atv1/viewmodels/venda_viewmodel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers.dart';

/// Testes de integração: ViewModel + Repository + SQLite real (em memória).
void main() {
  late Database db;
  late ProdutoRepository produtos;
  late VendaRepository vendas;
  late CaixaRepository caixa;
  late Sessao sessao;
  final agora = DateTime(2026, 12, 5, 9, 42);

  setUp(() async {
    db = await abrirBancoTeste();
    produtos = ProdutoRepository(db);
    vendas = VendaRepository(db);
    caixa = CaixaRepository(db);
    sessao = Sessao()..iniciar();
  });

  tearDown(() => db.close());

  test('venda grava itens, baixa estoque e lança entrada no caixa (RF03/04/05)',
      () async {
    final racao = await produtos.inserir(racaoCalopsita(quantidade: 10, minimo: 8));
    final vm = VendaViewModel(vendas, produtos, sessao, agora: () => agora);

    vm.definirQuantidade(racao, 2);
    vm.escolherPagamento('pix');
    expect(vm.total, 5980);

    final venda = await vm.finalizar();
    expect(venda, isNotNull);
    expect(venda!.valorTotal, 5980);

    final atualizado = await produtos.buscarPorId(racao.id!);
    expect(atualizado!.quantidade, 8);

    final resumo = await caixa.resumoDoDia(agora);
    expect(resumo.entradas, 5980);
    expect(resumo.saldo, 5980);
  });

  test('estoque insuficiente bloqueia a venda e não grava nada', () async {
    final alp = await produtos.inserir(alpiste(quantidade: 2));
    final vm = VendaViewModel(vendas, produtos, sessao, agora: () => agora);

    vm.definirQuantidade(alp, 3);
    vm.escolherPagamento('pix');
    expect(vm.erroDoItem(alp.id!), contains('restam 2 unidades'));
    expect(vm.podeFinalizar, isFalse);
    expect(await vm.finalizar(), isNull);

    expect((await produtos.buscarPorId(alp.id!))!.quantidade, 2);
    expect((await caixa.resumoDoDia(agora)).entradas, 0);
  });

  test('transação: falha no meio desfaz venda, estoque e caixa', () async {
    final racao = await produtos.inserir(racaoCalopsita(quantidade: 10));
    final alp = await produtos.inserir(alpiste(quantidade: 2));
    // Simula estoque alterado entre a tela e a gravação.
    await db.update('produto', {'quantidade_estoque': 1},
        where: 'id_produto = ?', whereArgs: [alp.id]);

    final vm = VendaViewModel(vendas, produtos, sessao, agora: () => agora);
    vm.definirQuantidade(racao, 2);
    vm.definirQuantidade(alp, 2); // tela ainda acha que há 2
    vm.escolherPagamento('dinheiro');

    expect(await vm.finalizar(), isNull);
    expect(vm.erroGeral, contains('Estoque insuficiente'));
    expect((await produtos.buscarPorId(racao.id!))!.quantidade, 10);
    expect(await db.query('venda'), isEmpty);
    expect(await db.query('movimento_caixa'), isEmpty);
  });

  test('cancelamento devolve estoque e gera estorno no caixa', () async {
    final racao = await produtos.inserir(racaoCalopsita(quantidade: 10));
    final vm = VendaViewModel(vendas, produtos, sessao, agora: () => agora);
    vm.definirQuantidade(racao, 2);
    vm.escolherPagamento('pix');
    final venda = await vm.finalizar();

    await vendas.cancelar(venda!.id!, agora: agora);
    expect((await produtos.buscarPorId(racao.id!))!.quantidade, 10);
    final resumo = await caixa.resumoDoDia(agora);
    expect(resumo.saldo, 0);
    final v = await db.query('venda');
    expect(v.single['status'], 'cancelada');
  });

  test('venda sem sessão ativa é negada (OWASP A01)', () async {
    final racao = await produtos.inserir(racaoCalopsita());
    final semSessao = Sessao();
    final vm = VendaViewModel(vendas, produtos, semSessao, agora: () => agora);
    vm.definirQuantidade(racao, 1);
    vm.escolherPagamento('pix');
    await expectLater(vm.finalizar(), throwsA(isA<AcessoNegadoException>()));
    expect(await db.query('venda'), isEmpty);
  });

  test('após a venda, produto que atinge o mínimo entra nos alertas como novo',
      () async {
    final racao = await produtos.inserir(racaoCalopsita(quantidade: 10, minimo: 8));
    await produtos.inserir(alpiste(quantidade: 2));
    final estoque = EstoqueViewModel(produtos, sessao, agora: () => agora);
    await estoque.carregar();
    expect(estoque.alertasEstoque.length, 1);

    final vm = VendaViewModel(vendas, produtos, sessao, agora: () => agora);
    vm.definirQuantidade(racao, 2);
    vm.escolherPagamento('pix');
    await vm.finalizar();

    await estoque.atualizarAlertas();
    expect(estoque.alertasEstoque.length, 2);
    expect(estoque.novosAlertas, contains(racao.id));
  });

  test('alertas de validade listam produtos com até 30 dias', () async {
    await produtos.inserir(vermifugo(DateTime(2026, 12, 18)));
    await produtos.inserir(vermifugo(DateTime(2027, 6, 1)).copyWith(nome: 'Outro'));
    final lista = await produtos.vencendo(agora);
    expect(lista.map((p) => p.nome), ['Vermífugo aves 20 ml']);
  });

  test('venda lista apenas os itens escolhidos; busca vazia não mostra estoque (rodada 1)',
      () async {
    final racao = await produtos.inserir(racaoCalopsita(quantidade: 10));
    await produtos.inserir(alpiste(quantidade: 2));
    final vm = VendaViewModel(vendas, produtos, sessao, agora: () => agora);

    await vm.buscar('');
    expect(vm.resultadosBusca, isEmpty);
    expect(vm.itensCarrinho, isEmpty);

    await vm.buscar('raç');
    expect(vm.resultadosBusca.map((p) => p.nome), ['Ração para calopsita 1 kg']);

    vm.adicionarDaBusca(racao);
    expect(vm.resultadosBusca, isEmpty);
    expect(vm.itensCarrinho.map((p) => p.nome), ['Ração para calopsita 1 kg']);
    expect(vm.quantidadeDe(racao.id!), 1);
  });
}
