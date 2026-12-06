import 'package:atv1/data/operacoes.dart';
import 'package:atv1/data/repositorios.dart';
import 'package:atv1/models/modelos.dart';
import 'package:atv1/services/sessao.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

void main() {
  group('Caixa e vendas', () {
    test('não vende sem abrir o caixa', () async {
      final loja = await lojaTeste();
      final p = await loja.produtos.inserir(alpiste(), estoqueInicial: 20);
      expect(
          () => loja.vendas.registrar(
              itens: [ItemVenda(idProduto: p.id, descricao: p.nome, quantidade: 1, precoUnitario: 850)],
              formaPagamento: 'dinheiro'),
          throwsA(isA<RegraException>()));
    });

    test('venda finalizada baixa estoque e entra no caixa; granel aceita kg fracionado', () async {
      final loja = await lojaTeste();
      final r = await loja.produtos.inserir(racaoGranel(), estoqueInicial: 30);
      await loja.caixa.abrir(5000);
      final v = await loja.vendas.registrar(itens: [
        ItemVenda(idProduto: r.id, descricao: r.nome, formaVenda: 'granel', quantidade: 2.5, precoUnitario: 1290, custoUnitario: 800),
      ], formaPagamento: 'dinheiro');
      expect(v.valorTotal, 3225);
      expect((await loja.produtos.buscar(r.id!))!.quantidade, closeTo(27.5, 1e-9));
      final caixa = await loja.caixa.sessaoAberta();
      final resumo = await loja.caixa.resumoSessao(caixa!['id_caixa'] as int);
      expect(resumo['esperado_dinheiro'], 5000 + 3225);
      final fechamento = await loja.caixa.fechar(8200);
      expect(fechamento['diferenca'], 8200 - 8225);
    });

    test('estoque insuficiente bloqueia a venda', () async {
      final loja = await lojaTeste();
      final p = await loja.produtos.inserir(alpiste(), estoqueInicial: 1);
      await loja.caixa.abrir(0);
      expect(
          () => loja.vendas.registrar(
              itens: [ItemVenda(idProduto: p.id, descricao: p.nome, quantidade: 3, precoUnitario: 850)],
              formaPagamento: 'pix'),
          throwsA(isA<RegraException>()));
    });

    test('pagamento misto registra cada forma separadamente', () async {
      final loja = await lojaTeste();
      final p = await loja.produtos.inserir(alpiste(), estoqueInicial: 10);
      await loja.caixa.abrir(0);
      expect(
          () => loja.vendas.registrar(
              itens: [ItemVenda(idProduto: p.id, descricao: p.nome, quantidade: 2, precoUnitario: 850)],
              formaPagamento: 'misto',
              partesMisto: const [ParteMisto('dinheiro', 1000), ParteMisto('debito', 500)]),
          throwsA(isA<RegraException>()));
      await loja.vendas.registrar(
          itens: [ItemVenda(idProduto: p.id, descricao: p.nome, quantidade: 2, precoUnitario: 850)],
          formaPagamento: 'misto',
          partesMisto: const [ParteMisto('dinheiro', 1000), ParteMisto('debito', 700)]);
      final formas = await loja.relatorios.porFormaPagamento(Periodo.dia(DateTime(2026, 12, 6)));
      final mapa = {for (final s in formas) s.rotulo: s.valor};
      expect(mapa['dinheiro'], 1000);
      expect(mapa['debito'], 700);
    });

    test('fiado (em débito) exige cliente, gera conta a receber e a baixa finaliza a venda', () async {
      final loja = await lojaTeste();
      final p = await loja.produtos.inserir(alpiste(), estoqueInicial: 10);
      await loja.caixa.abrir(0);
      final item = [ItemVenda(idProduto: p.id, descricao: p.nome, quantidade: 1, precoUnitario: 850)];
      expect(() => loja.vendas.registrar(itens: item, formaPagamento: 'ag_pagamento', statusPagamento: 'em_debito'),
          throwsA(isA<RegraException>()));
      final c = await loja.clientes.salvar(Cliente(nome: 'Dona Maria', criadoEm: DateTime(2026)));
      final v = await loja.vendas.registrar(
          itens: item, formaPagamento: 'ag_pagamento', statusPagamento: 'em_debito', idCliente: c.id, nomeCliente: c.nome);
      expect(v.statusPagamento, 'em_debito');
      final contas = await loja.contas.listar(tipo: 'receber');
      expect(contas, hasLength(1));
      expect((await loja.caixa.resumo(Periodo.dia(DateTime(2026, 12, 6)))).entradas, 0);
      await loja.contas.baixar(contas.first.id!, valor: 850, formaPagamento: 'pix');
      final venda = await loja.db.query('venda', where: 'id_venda = ?', whereArgs: [v.id]);
      expect(venda.first['status_pagamento'], 'finalizado');
      expect((await loja.caixa.resumo(Periodo.dia(DateTime(2026, 12, 6)))).entradas, 850);
    });

    test('cancelamento devolve estoque e estorna (só master)', () async {
      final loja = await lojaTeste();
      final p = await loja.produtos.inserir(alpiste(), estoqueInicial: 10);
      await loja.caixa.abrir(0);
      final v = await loja.vendas.registrar(
          itens: [ItemVenda(idProduto: p.id, descricao: p.nome, quantidade: 4, precoUnitario: 850)],
          formaPagamento: 'credito');
      await loja.vendas.cancelar(v.id!, 'Cliente desistiu');
      expect((await loja.produtos.buscar(p.id!))!.quantidade, 10);
      final i = await loja.relatorios.indicadores(Periodo.dia(DateTime(2026, 12, 6)));
      expect(i.faturamento, 0);
    });

    test('vendedor não dá desconto acima do limite', () async {
      final loja = await lojaTeste();
      final p = await loja.produtos.inserir(alpiste(), estoqueInicial: 10);
      await loja.auth.criarUsuario(nome: 'Kleber', login: 'kleber', senha: '123456');
      final s = Sessao();
      await loja.auth.entrar('kleber', '123456', s);
      final vendas = VendaService(loja.db, s, loja.agora, ProdutoRepository(loja.db, s, loja.agora), loja.config);
      final caixa = CaixaRepository(loja.db, s, loja.agora, loja.produtos, loja.config);
      await caixa.abrir(0);
      final item = [ItemVenda(idProduto: p.id, descricao: p.nome, quantidade: 10, precoUnitario: 1000)];
      expect(() => vendas.registrar(itens: item, formaPagamento: 'pix', desconto: 2000), throwsA(isA<RegraException>()));
      final v = await vendas.registrar(itens: item, formaPagamento: 'pix', desconto: 1000);
      expect(v.valorTotal, 9000);
    });
  });

  group('Livro caixa, retiradas e contas', () {
    test('saída com destino e retirada de mercadoria (pró-labore) fora do saldo de dinheiro', () async {
      final loja = await lojaTeste();
      final p = await loja.produtos.inserir(racaoGranel(), estoqueInicial: 10);
      await loja.caixa.lancarSaida(valor: 12000, destino: 'desp_loja', formaPagamento: 'pix', descricao: 'Conta de luz');
      await loja.caixa.retirarMercadoria(itens: [(idProduto: p.id!, quantidade: 2.0)], descricao: 'Consumo de casa');
      final r = await loja.caixa.resumo(Periodo.dia(DateTime(2026, 12, 6)));
      expect(r.saidas, 12000);
      expect(r.retiradasMercadoria, 1600); // 2 kg pelo custo de R$ 8,00
      expect((await loja.produtos.buscar(p.id!))!.quantidade, 8);
      final destinos = await loja.relatorios.saidasPorDestino(Periodo.dia(DateTime(2026, 12, 6)));
      expect(destinos.map((s) => s.rotulo), containsAll(['desp_loja', 'pro_labore']));
    });

    test('contas parceladas, recorrentes, baixa parcial e calendário', () async {
      final loja = await lojaTeste();
      final ids = await loja.contas.criar(
          tipo: 'pagar', descricao: 'Fornecedor ração', valor: 10000, vencimento: DateTime(2026, 12, 10), parcelas: 3);
      expect(ids, hasLength(3));
      final parcelas = await loja.contas.listar(tipo: 'pagar');
      expect(parcelas.fold<int>(0, (s, c) => s + c.valor), 10000);
      await loja.contas.criar(
          tipo: 'pagar', descricao: 'Aluguel', valor: 150000, vencimento: DateTime(2026, 12, 5), recorrente: true, mesesRecorrencia: 12);
      expect((await loja.contas.listar(tipo: 'pagar', situacao: 'vencidas')), hasLength(1));
      await loja.contas.baixar(parcelas.first.id!, valor: 2000, formaPagamento: 'pix');
      final depois = await loja.contas.listar(tipo: 'pagar', situacao: 'todas');
      expect(depois.firstWhere((c) => c.id == parcelas.first.id).valorPago, 2000);
      final cal = await loja.contas.calendario(2026, 12);
      expect(cal.keys, contains('2026-12-10'));
      expect(() => loja.contas.baixar(parcelas.first.id!, valor: 999999, formaPagamento: 'pix'), throwsA(isA<RegraException>()));
    });

    test('entrada de mercadoria com frete atualiza custo médio e gera contas a pagar', () async {
      final loja = await lojaTeste();
      final p = await loja.produtos.inserir(alpiste(), estoqueInicial: 10); // custo 500
      final f = await loja.fornecedores.salvar(const Fornecedor(nome: 'Distribuidora Paraná'));
      await loja.fornecedores.registrarEntrada(
          idFornecedor: f.id,
          itens: [(idProduto: p.id!, quantidade: 10, custoUnitario: 600, validade: null)],
          frete: 1000,
          pagoAgora: false,
          parcelas: 2,
          primeiroVencimento: DateTime(2026, 12, 20));
      final atual = (await loja.produtos.buscar(p.id!))!;
      expect(atual.quantidade, 20);
      // (10 × 500 + 10 × 700) / 20 = 600
      expect(atual.precoCusto, 600);
      final contas = await loja.contas.listar(tipo: 'pagar');
      expect(contas, hasLength(2));
      expect(contas.fold<int>(0, (s, c) => s + c.valor), 7000);
    });
  });

  group('Estoque', () {
    test('ajuste, perda e inventário geram movimentações', () async {
      final loja = await lojaTeste();
      final p = await loja.produtos.inserir(alpiste(), estoqueInicial: 10);
      await loja.produtos.ajustar(p.id!, 'perda', 2, 'Pacote rasgado');
      await loja.produtos.inventariar(p.id!, 7);
      expect((await loja.produtos.buscar(p.id!))!.quantidade, 7);
      final movs = await loja.produtos.movimentacoes(idProduto: p.id);
      expect(movs.length, 3);
      expect((await loja.produtos.listar(situacao: 'baixo')).map((e) => e.id), contains(p.id));
    });

    test('mesmo nome com outra forma de venda é permitido; duplicado igual não', () async {
      final loja = await lojaTeste();
      await loja.produtos.inserir(racaoGranel());
      await loja.produtos.inserir(racaoGranel().copyWith(formaVenda: 'fardo'));
      expect(() => loja.produtos.inserir(racaoGranel()), throwsA(anything));
    });

    test('reajuste em massa por categoria', () async {
      final loja = await lojaTeste();
      final p = await loja.produtos.inserir(racaoGranel(venda: 1000));
      await loja.produtos.inserir(alpiste());
      final n = await loja.produtos.reajustar(percentual: 10, categoria: 'racao');
      expect(n, 1);
      expect((await loja.produtos.buscar(p.id!))!.precoVenda, 1100);
    });
  });
}
