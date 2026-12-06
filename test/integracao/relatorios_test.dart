import 'package:atv1/data/operacoes.dart';
import 'package:atv1/models/modelos.dart';
import 'package:atv1/services/relatorio_pdf.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

void main() {
  test('indicadores, séries, alertas e relatório PDF do período', () async {
    final loja = await lojaTeste(agora: DateTime(2026, 12, 6, 15));
    final r = await loja.produtos.inserir(racaoGranel(), estoqueInicial: 100);
    final a = await loja.produtos.inserir(alpiste(), estoqueInicial: 50);
    await loja.caixa.abrir(0);
    // Vendas em dias diferentes de novembro e dezembro.
    for (final (dia, forma) in [(3, 'pix'), (10, 'dinheiro'), (17, 'debito'), (24, 'credito')]) {
      await loja.vendas.registrar(
        itens: [
          ItemVenda(idProduto: r.id, descricao: r.nome, formaVenda: 'granel', quantidade: 2, precoUnitario: 1290, custoUnitario: 800),
          ItemVenda(idProduto: a.id, descricao: a.nome, quantidade: 1, precoUnitario: 850, custoUnitario: 500),
        ],
        formaPagamento: forma,
        quando: DateTime(2026, 11, dia, 10),
      );
    }
    await loja.vendas.registrar(
      itens: [ItemVenda(idProduto: a.id, descricao: a.nome, quantidade: 2, precoUnitario: 850)],
      formaPagamento: 'misto',
      partesMisto: const [ParteMisto('dinheiro', 1000), ParteMisto('pix', 700)],
      quando: DateTime(2026, 12, 2, 9),
    );
    await loja.caixa.lancarSaida(valor: 5000, destino: 'fornecedor', formaPagamento: 'boleto', descricao: 'Compra', quando: DateTime(2026, 11, 5));
    await loja.caixa.lancarSaida(valor: 3000, destino: 'dp_rh', formaPagamento: 'pix', descricao: 'Salário', quando: DateTime(2026, 11, 30));

    final nov = Periodo.mes(2026, 11);
    final i = await loja.relatorios.indicadores(nov);
    expect(i.vendas, 4);
    expect(i.faturamento, 4 * (2580 + 850));
    expect(i.compras, 5000);
    expect(i.pessoal, 3000);
    expect(i.resultado, i.faturamento - 8000);
    expect(i.ticketMedio, 3430);
    expect(i.lucroBruto, 4 * (2 * 490 + 350));

    expect((await loja.relatorios.porDia(nov)).length, 30);
    final semana = await loja.relatorios.porDiaSemana(nov);
    expect(semana.length, 7);
    expect((await loja.relatorios.porFormaVenda(nov)).map((s) => s.rotulo), containsAll(['granel', 'und_pct']));
    expect((await loja.relatorios.porEspecie(nov)).map((s) => s.rotulo), containsAll(['caes', 'passaros']));
    expect((await loja.relatorios.topProdutos(nov)).first.rotulo, 'Ração Golden adulto');
    expect((await loja.relatorios.porFaixaValor(nov)).fold<int>(0, (s, f) => s + f.quantidade), 4);
    expect((await loja.relatorios.porHora(nov)).single.rotulo, '10h');
    expect((await loja.relatorios.fornecedoresPagos(nov)).single.valor, 5000);

    final tudo = await loja.relatorios.historicoCompleto();
    final meses = await loja.relatorios.mensal(tudo);
    expect(meses.map((m) => m.mes.month), containsAll([11, 12]));
    final mix = await loja.relatorios.formasPorMes(tudo);
    expect(mix['2026-12'], {'dinheiro': 1000, 'pix': 700});

    final alertas = await loja.relatorios.alertas(nov);
    expect(alertas.first.titulo, 'Dados');
    expect(alertas.first.tipo, 'ruim'); // 26 dias sem venda em novembro

    final pdf = await RelatorioPdf.gerar(loja, tudo);
    expect(pdf.length, greaterThan(2000));
    expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
    expect(RelatorioPdf.t('▲ 10% • “ok”'), '+ 10% - "ok"');
  });
}
