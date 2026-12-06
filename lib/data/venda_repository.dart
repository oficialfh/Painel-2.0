import 'package:sqflite/sqflite.dart';

import '../models/venda.dart';

class EstoqueInsuficienteException implements Exception {
  final String produto;
  final int disponivel;
  EstoqueInsuficienteException(this.produto, this.disponivel);

  @override
  String toString() =>
      'Estoque insuficiente: restam $disponivel unidades de $produto. Diminua a quantidade.';
}

class VendaVaziaException implements Exception {
  @override
  String toString() => 'Adicione pelo menos um produto à venda.';
}

/// Registro de vendas. Venda, itens, baixa de estoque e entrada no caixa
/// são gravados em UMA transação: ou tudo é salvo, ou nada é (RF03/RF04/RF05).
class VendaRepository {
  final Database db;
  VendaRepository(this.db);

  Future<Venda> registrar({
    required List<ItemVenda> itens,
    required String formaPagamento,
    required DateTime agora,
    int? idCliente,
    String? nomeCliente,
  }) async {
    final validos = itens.where((i) => i.quantidade > 0).toList();
    if (validos.isEmpty) throw VendaVaziaException();
    if (!formasPagamento.contains(formaPagamento)) {
      throw ArgumentError('Forma de pagamento inválida');
    }

    return db.transaction<Venda>((txn) async {
      // Revalida estoque dentro da transação (fonte da verdade é o banco).
      for (final item in validos) {
        final r = await txn.query('produto',
            columns: ['quantidade_estoque', 'nome', 'ativo'],
            where: 'id_produto = ?',
            whereArgs: [item.idProduto],
            limit: 1);
        if (r.isEmpty || r.first['ativo'] != 1) {
          throw StateError('Produto indisponível');
        }
        final disp = r.first['quantidade_estoque'] as int;
        if (item.quantidade > disp) {
          throw EstoqueInsuficienteException(r.first['nome'] as String, disp);
        }
      }

      final total = validos.fold<int>(0, (s, i) => s + i.subtotal);
      final lucro = validos.fold<int>(0, (s, i) => s + i.lucro);

      final idVenda = await txn.insert('venda', {
        'data_hora': agora.toIso8601String(),
        'forma_pagamento': formaPagamento,
        'valor_total': total,
        'lucro_total': lucro,
        'status': 'concluida',
        'id_cliente': idCliente,
      });

      for (final item in validos) {
        await txn.insert('item_venda', item.toMap(idVenda));
        await txn.rawUpdate(
          'UPDATE produto SET quantidade_estoque = quantidade_estoque - ? WHERE id_produto = ?',
          [item.quantidade, item.idProduto],
        );
      }

      await txn.insert('movimento_caixa', {
        'tipo': 'entrada',
        'valor': total,
        'descricao': 'Venda #$idVenda',
        'forma_pagamento': formaPagamento,
        'data_hora': agora.toIso8601String(),
        'id_venda': idVenda,
      });

      return Venda(
        id: idVenda,
        dataHora: agora,
        formaPagamento: formaPagamento,
        valorTotal: total,
        lucroTotal: lucro,
        itens: validos,
        idCliente: idCliente,
        nomeCliente: nomeCliente,
      );
    });
  }

  /// Cancelamento: não apaga a venda. Devolve estoque e gera estorno no caixa.
  Future<void> cancelar(int idVenda, {required DateTime agora}) async {
    await db.transaction((txn) async {
      final v = await txn.query('venda',
          where: 'id_venda = ?', whereArgs: [idVenda], limit: 1);
      if (v.isEmpty || v.first['status'] == 'cancelada') return;
      final itens = await txn
          .query('item_venda', where: 'id_venda = ?', whereArgs: [idVenda]);
      for (final i in itens) {
        await txn.rawUpdate(
          'UPDATE produto SET quantidade_estoque = quantidade_estoque + ? WHERE id_produto = ?',
          [i['quantidade'], i['id_produto']],
        );
      }
      await txn.update('venda', {'status': 'cancelada'},
          where: 'id_venda = ?', whereArgs: [idVenda]);
      await txn.insert('movimento_caixa', {
        'tipo': 'saida',
        'valor': v.first['valor_total'],
        'descricao': 'Estorno venda #$idVenda',
        'forma_pagamento': v.first['forma_pagamento'],
        'data_hora': agora.toIso8601String(),
        'id_venda': idVenda,
      });
    });
  }

  Future<List<Venda>> listarPeriodo(DateTime inicio, DateTime fim) async {
    final r = await db.query('venda',
        where: 'data_hora >= ? AND data_hora < ?',
        whereArgs: [inicio.toIso8601String(), fim.toIso8601String()],
        orderBy: 'data_hora DESC');
    return r.map(Venda.fromMap).toList();
  }

  /// Produtos mais vendidos no período (apenas vendas concluídas).
  Future<List<Map<String, Object?>>> maisVendidos(DateTime inicio, DateTime fim,
      {int limite = 5}) {
    return db.rawQuery('''
      SELECT p.nome AS nome, SUM(i.quantidade) AS quantidade, SUM(i.subtotal) AS total
      FROM item_venda i
      JOIN venda v ON v.id_venda = i.id_venda
      JOIN produto p ON p.id_produto = i.id_produto
      WHERE v.status = 'concluida' AND v.data_hora >= ? AND v.data_hora < ?
      GROUP BY p.id_produto
      ORDER BY quantidade DESC
      LIMIT ?
    ''', [inicio.toIso8601String(), fim.toIso8601String(), limite]);
  }
}
