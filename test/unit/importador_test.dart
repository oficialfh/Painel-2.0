import 'package:atv1/data/relatorios.dart';
import 'package:atv1/models/modelos.dart';
import 'package:atv1/services/importador_planilha.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

/// Dados 100% fictícios, no mesmo formato da planilha FLUXO DE CAIXA OFICIAL.
const _cab = [
  'DATA', 'HORA', 'NOME DO CLIENTE ', 'TELEFONE', 'DESCRIÇÃO DOS PRODUTOS ', 'TIPO', 'KG', 'QTD', 'ENTRADA R\$',
  'PAGAMENTO', 'STATUS', 'SAIDA R\$', 'DESTINO', 'FORMA DE PGT', 'DESCRIÇÃO ', 'MES', 'ANO', 'Observações'
];

List<Object?> _l({
  Object? dia, Object? hora, String? cliente, String? tel, String? produto, String? tipo, Object? kg, Object? qtd,
  Object? entrada, String? pag, String? status, Object? saida, String? destino, String? formaSai, String? descSai,
  String? mes, String? ano, String? obs,
}) =>
    [dia, hora, cliente, tel, produto, tipo, kg, qtd, entrada, pag, status, saida, destino, formaSai, descSai, mes, ano, obs];

void main() {
  group('regras de limpeza', () {
    test('1. variações do mesmo produto viram a mesma chave', () {
      expect(chaveProduto('Paçoca'), chaveProduto('PAÇOCAS'));
      expect(chaveProduto('Coca-Cola 2 Litros'), chaveProduto('COCA COLA 2L'));
      expect(chaveProduto('Ração de Gato'), chaveProduto('RACAO GATO'));
      expect(chaveProduto('Alpiste'), isNot(chaveProduto('Painço')));
    });

    test('2. quantidade separada da descrição', () {
      expect(separarQuantidade('4 PAÇOCAS'), (4.0, 'PAÇOCAS'));
      expect(separarQuantidade('2 UN COCA COLA'), (2.0, 'COCA COLA'));
      expect(separarQuantidade('1,5 ALPISTE'), (1.5, 'ALPISTE'));
      expect(separarQuantidade('RAÇÃO GOLDEN 15KG').$1, isNull);
    });

    test('3. tipo vazio fica não informado', () {
      expect(formaVendaDe(null), '');
      expect(formaVendaDe('A GRANEL/KG'), 'granel');
      expect(formaVendaDe('UND/PCT'), 'und_pct');
      expect(formaVendaDe('FARDO'), 'fardo');
      expect(formaVendaDe('MERCADORIAS DIVERSAS'), 'diversos');
    });

    test('4. meses com erro de digitação', () {
      expect(mesDeTexto('NOVENBRO'), 11);
      expect(mesDeTexto('MARCO'), 3);
      expect(mesDeTexto('Março'), 3);
      expect(mesDeTexto('12'), 12);
      expect(mesDeTexto('XYZ'), isNull);
    });

    test('5. formas combinadas separadas', () {
      expect(formasDePagamento('DINHEIRO E DÉBITO'), ['dinheiro', 'debito']);
      expect(formasDePagamento('PIX'), ['pix']);
      expect(formasDePagamento('CRÉDITO PARCELADO'), ['credito_parcelado']);
      expect(formasDePagamento('AG. PAGAMENTO'), ['ag_pagamento']);
      expect(formasDePagamento('CAIXA/ESTOQUE'), ['caixa_estoque']);
      expect(statusDe('EM DÉBITO', 'pix'), 'em_debito');
      expect(statusDe(null, 'ag_pagamento'), 'aguardando');
      expect(destinoDe('PRO LABORE '), 'pro_labore');
      expect(destinoDe('DESP . LOJA'), 'desp_loja');
      expect(destinoDe('MEI & IMPOSTOS '), 'mei_impostos');
    });
  });

  test('6. leitura completa, gravação e balanço', () async {
    final linhas = <List<Object?>>[
      _cab,
      _l(dia: '17', hora: '9:30', cliente: 'Cliente Teste A', tel: '41 99999-0000', produto: '4 PAÇOCAS', tipo: 'UND/PCT',
          entrada: 'R\$ 4,00', pag: 'PIX', status: 'FINALIZADO', mes: 'OUTUBRO', ano: '2025'),
      _l(dia: '17', produto: 'Paçoca', entrada: 2.0, pag: 'DINHEIRO', mes: 'OUTUBRO', ano: '2025'),
      _l(dia: '18', produto: 'RAÇÃO GOLDEN', tipo: 'A GRANEL/KG', kg: '2,5', entrada: 'R\$ 32,25', pag: 'DINHEIRO E DÉBITO',
          mes: 'NOVENBRO', ano: '2025'),
      // Sem mês e sem ano: herdados da linha anterior.
      _l(dia: '19', cliente: 'Cliente Teste A', produto: 'ALPISTE', entrada: 10, pag: 'AG. PAGAMENTO', status: 'EM DÉBITO'),
      _l(dia: '19', saida: '-R\$ 50,00', destino: 'DESP . LOJA', formaSai: 'PIX', descSai: 'Material de limpeza',
          mes: 'NOVEMBRO', ano: '2025'),
      _l(dia: '20', saida: 30, destino: 'PRO LABORE ', formaSai: 'CAIXA/ESTOQUE', produto: '1 ração', mes: 'NOVEMBRO', ano: '2025'),
      _l(), // linha vazia
      _l(mes: 'DEZEMBRO', ano: '2025'), // sem valores
    ];
    final fornecedores = <List<Object?>>[
      [null, 'Descrição', 'Quantidade', 'Cliente', 'Entradas', 'Saídas', 'Forma de Pagamento'],
      [DateTime(2025, 11, 3), 'Ração', '10', 'Fornecedor: Distribuidora Fictícia', 'R\$ 40,00', '-R\$ 357,26', 'Débito'],
      [DateTime(2025, 11, 5), 'Salário', null, 'Fornecedor: Funcionário', null, '-R\$ 600,00', 'Pix'],
    ];
    final plano = PlanoImportacao();
    lerFluxoDeCaixa(linhas, plano, hoje: DateTime(2026, 12, 6));
    lerFornecedores(fornecedores, plano);
    unificarProdutos(plano);

    expect(plano.vendas, hasLength(4));
    expect(plano.faturamento, 400 + 200 + 3225 + 1000);
    expect(plano.produtos.length, 3); // paçoca, ração golden, alpiste
    final pacoca = plano.produtos[chaveProduto('paçoca')]!;
    expect(pacoca.vendas, 2);
    expect(pacoca.somaQtd, 5);
    expect(plano.quantidadesSeparadas, 1);
    expect(plano.pagamentosMistos, 1);
    expect(plano.datasDeduzidas, 1);
    expect(plano.vendas[3].data, DateTime(2025, 11, 19, 12));
    expect(plano.vendas[2].item.quantidade, 2.5);
    expect(plano.saidas, hasLength(4));
    expect(plano.totalSaidas, 5000 + 3000 + 35726 + 60000);
    expect(plano.fornecedores, contains('Distribuidora Fictícia'));
    expect(plano.clientes, hasLength(1));

    final loja = await lojaTeste();
    final r = await gravarPlano(loja.db, plano, idUsuario: loja.sessao.idUsuario);
    expect(r.produtosCriados, 3);
    expect(r.contasAbertas, 1);
    expect(await existeImportacao(loja.db), isTrue);
    final periodo = Periodo.intervalo(DateTime(2025, 10, 1), DateTime(2025, 12, 31));
    final rel = RelatorioRepository(loja.db, loja.agora);
    final ind = await rel.indicadores(periodo);
    expect(ind.faturamento, 4825);
    final formas = {for (final s in await rel.porFormaPagamento(periodo)) s.rotulo: s.valor};
    expect(formas['dinheiro'], 200 + 1612);
    expect(formas['debito'], 1613);
    // O histórico não mexe no estoque atual, e os produtos ficam para completar.
    final incompletos = await loja.produtos.listar(situacao: 'incompleto');
    expect(incompletos, hasLength(3));
    expect(incompletos.every((p) => p.quantidade == 0), isTrue);
    // Reimportar sem duplicar.
    await limparImportacao(loja.db);
    expect(await existeImportacao(loja.db), isFalse);
    await gravarPlano(loja.db, plano);
    expect((await rel.indicadores(periodo)).faturamento, 4825);
    expect((await loja.produtos.listar()).length, 3);
  });
}
