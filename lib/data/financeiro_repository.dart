import 'package:sqflite/sqflite.dart';

class IndicadoresFinanceiros {
  final int faturamento; // vendas concluídas
  final int lucroBruto;
  final int quantidadeVendas;
  final int saidas; // saídas de caixa (compras, despesas, estornos)
  final int valorEmEstoque; // custo do estoque atual

  const IndicadoresFinanceiros({
    required this.faturamento,
    required this.lucroBruto,
    required this.quantidadeVendas,
    required this.saidas,
    required this.valorEmEstoque,
  });

  int get ticketMedio =>
      quantidadeVendas == 0 ? 0 : (faturamento / quantidadeVendas).round();
  double get margem => faturamento == 0 ? 0 : lucroBruto * 100 / faturamento;
  int get resultado => faturamento - saidas;
}

class ValorPorChave {
  final String chave;
  final int valor;
  final int quantidade;
  const ValorPorChave(this.chave, this.valor, this.quantidade);
}

/// Consultas agregadas do dashboard Financeiro (pedido da rodada 1).
/// Usa SUM/COUNT no banco, sem carregar listas inteiras (RNF03).
class FinanceiroRepository {
  final Database db;
  FinanceiroRepository(this.db);

  Future<IndicadoresFinanceiros> indicadores(DateTime inicio, DateTime fim) async {
    final args = [inicio.toIso8601String(), fim.toIso8601String()];
    final v = await db.rawQuery('''
      SELECT COALESCE(SUM(valor_total), 0) AS faturamento,
             COALESCE(SUM(lucro_total), 0) AS lucro,
             COUNT(*) AS qtd
      FROM venda
      WHERE status = 'concluida' AND data_hora >= ? AND data_hora < ?
    ''', args);
    final s = await db.rawQuery('''
      SELECT COALESCE(SUM(valor), 0) AS saidas
      FROM movimento_caixa
      WHERE tipo = 'saida' AND data_hora >= ? AND data_hora < ?
    ''', args);
    final e = await db.rawQuery('''
      SELECT COALESCE(SUM(quantidade_estoque * preco_custo), 0) AS valor
      FROM produto WHERE ativo = 1
    ''');
    return IndicadoresFinanceiros(
      faturamento: v.first['faturamento'] as int,
      lucroBruto: v.first['lucro'] as int,
      quantidadeVendas: v.first['qtd'] as int,
      saidas: s.first['saidas'] as int,
      valorEmEstoque: e.first['valor'] as int,
    );
  }

  /// Faturamento por dia (aaaa-mm-dd) no período.
  Future<List<ValorPorChave>> vendasPorDia(DateTime inicio, DateTime fim) async {
    final r = await db.rawQuery('''
      SELECT substr(data_hora, 1, 10) AS dia, SUM(valor_total) AS total, COUNT(*) AS qtd
      FROM venda
      WHERE status = 'concluida' AND data_hora >= ? AND data_hora < ?
      GROUP BY dia ORDER BY dia
    ''', [inicio.toIso8601String(), fim.toIso8601String()]);
    return r
        .map((m) =>
            ValorPorChave(m['dia'] as String, m['total'] as int, m['qtd'] as int))
        .toList();
  }

  Future<List<ValorPorChave>> porFormaPagamento(DateTime inicio, DateTime fim) async {
    final r = await db.rawQuery('''
      SELECT forma_pagamento AS forma, SUM(valor_total) AS total, COUNT(*) AS qtd
      FROM venda
      WHERE status = 'concluida' AND data_hora >= ? AND data_hora < ?
      GROUP BY forma ORDER BY total DESC
    ''', [inicio.toIso8601String(), fim.toIso8601String()]);
    return r
        .map((m) =>
            ValorPorChave(m['forma'] as String, m['total'] as int, m['qtd'] as int))
        .toList();
  }

  Future<List<ValorPorChave>> maisVendidos(DateTime inicio, DateTime fim,
      {int limite = 5}) async {
    final r = await db.rawQuery('''
      SELECT p.nome AS nome, SUM(i.subtotal) AS total, SUM(i.quantidade) AS qtd
      FROM item_venda i
      JOIN venda v ON v.id_venda = i.id_venda
      JOIN produto p ON p.id_produto = i.id_produto
      WHERE v.status = 'concluida' AND v.data_hora >= ? AND v.data_hora < ?
      GROUP BY p.id_produto
      ORDER BY qtd DESC, total DESC
      LIMIT ?
    ''', [inicio.toIso8601String(), fim.toIso8601String(), limite]);
    return r
        .map((m) =>
            ValorPorChave(m['nome'] as String, m['total'] as int, m['qtd'] as int))
        .toList();
  }
}
