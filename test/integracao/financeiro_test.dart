import 'package:atv1/data/caixa_repository.dart';
import 'package:atv1/data/financeiro_repository.dart';
import 'package:atv1/data/produto_repository.dart';
import 'package:atv1/data/venda_repository.dart';
import 'package:atv1/models/venda.dart';
import 'package:atv1/viewmodels/financeiro_viewmodel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers.dart';

/// Dashboard Financeiro (pedido na rodada 1 de validação).
void main() {
  late Database db;
  late ProdutoRepository produtos;
  late VendaRepository vendas;
  final hoje = DateTime(2026, 12, 5, 18);

  Future<Venda> vender(int idProduto, int qtd, int preco, int custo, String forma,
      DateTime quando) {
    return vendas.registrar(
      itens: [
        ItemVenda(
            idProduto: idProduto,
            nomeProduto: 'p',
            quantidade: qtd,
            precoUnitario: preco,
            custoUnitario: custo),
      ],
      formaPagamento: forma,
      agora: quando,
    );
  }

  setUp(() async {
    db = await abrirBancoTeste();
    produtos = ProdutoRepository(db);
    vendas = VendaRepository(db);
  });
  tearDown(() => db.close());

  test('indicadores somam vendas concluídas, lucro, saídas e estoque', () async {
    final racao = await produtos.inserir(racaoCalopsita(quantidade: 10));
    final alp = await produtos.inserir(alpiste(quantidade: 2));
    await vender(racao.id!, 2, 2990, 2000, 'pix', hoje); // 5980 / lucro 1980
    await vender(alp.id!, 1, 850, 500, 'dinheiro', hoje.subtract(const Duration(days: 2)));
    final cancelada =
        await vender(racao.id!, 1, 2990, 2000, 'debito', hoje.subtract(const Duration(days: 1)));
    await vendas.cancelar(cancelada.id!, agora: hoje);
    await CaixaRepository(db).lancarSaida(
        valor: 1000, descricao: 'Sacolas', formaPagamento: 'dinheiro', agora: hoje);

    final vm = FinanceiroViewModel(FinanceiroRepository(db), agora: () => hoje);
    await vm.carregar(); // padrão: 7 dias
    final ind = vm.indicadores!;
    expect(ind.faturamento, 5980 + 850);
    expect(ind.lucroBruto, 1980 + 350);
    expect(ind.quantidadeVendas, 2);
    expect(ind.ticketMedio, ((5980 + 850) / 2).round());
    expect(ind.saidas, 1000 + 2990); // saída manual + estorno da cancelada
    // Estoque atual: ração 8 (10 - 2) x 2000 + alpiste 1 x 500
    expect(ind.valorEmEstoque, 8 * 2000 + 1 * 500);
  });

  test('gráfico por dia preenche dias sem venda com zero', () async {
    final racao = await produtos.inserir(racaoCalopsita(quantidade: 10));
    await vender(racao.id!, 1, 2990, 2000, 'pix', hoje);
    final vm = FinanceiroViewModel(FinanceiroRepository(db), agora: () => hoje);
    await vm.carregar();
    expect(vm.porDia.length, 7);
    expect(vm.porDia.last.chave, '2026-12-05');
    expect(vm.porDia.last.valor, 2990);
    expect(vm.porDia.first.valor, 0);
  });

  test('período Hoje ignora vendas de dias anteriores', () async {
    final racao = await produtos.inserir(racaoCalopsita(quantidade: 10));
    await vender(racao.id!, 1, 2990, 2000, 'pix', hoje);
    await vender(racao.id!, 1, 2990, 2000, 'pix', hoje.subtract(const Duration(days: 3)));
    final vm = FinanceiroViewModel(FinanceiroRepository(db), agora: () => hoje);
    await vm.escolher(Periodo.hoje);
    expect(vm.indicadores!.quantidadeVendas, 1);
    await vm.escolher(Periodo.trintaDias);
    expect(vm.indicadores!.quantidadeVendas, 2);
  });

  test('formas de pagamento e ranking de mais vendidos', () async {
    final racao = await produtos.inserir(racaoCalopsita(quantidade: 10));
    final alp = await produtos.inserir(alpiste(quantidade: 5));
    await vender(racao.id!, 1, 2990, 2000, 'pix', hoje);
    await vender(alp.id!, 3, 850, 500, 'dinheiro', hoje);
    final vm = FinanceiroViewModel(FinanceiroRepository(db), agora: () => hoje);
    await vm.carregar();
    expect(vm.porPagamento.map((p) => p.chave), ['pix', 'dinheiro']);
    expect(vm.maisVendidos.first.chave, 'Alpiste 500 g');
    expect(vm.maisVendidos.first.quantidade, 3);
  });
}
