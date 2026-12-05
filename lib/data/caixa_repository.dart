import 'package:sqflite/sqflite.dart';

import '../models/movimento_caixa.dart';

class ResumoCaixa {
  final int entradas;
  final int saidas;
  const ResumoCaixa(this.entradas, this.saidas);
  int get saldo => entradas - saidas;
}

/// Movimentos de caixa. Entradas de venda são criadas pelo VendaRepository;
/// aqui ficam as saídas manuais e as consultas de saldo (RF05).
class CaixaRepository {
  final Database db;
  CaixaRepository(this.db);

  Future<int> lancarSaida({
    required int valor,
    required String descricao,
    required String formaPagamento,
    required DateTime agora,
  }) {
    return db.insert(
      'movimento_caixa',
      MovimentoCaixa(
        tipo: 'saida',
        valor: valor,
        descricao: descricao.trim(),
        formaPagamento: formaPagamento,
        dataHora: agora,
      ).toMap(),
    );
  }

  Future<ResumoCaixa> resumoDoDia(DateTime dia) async {
    final ini = DateTime(dia.year, dia.month, dia.day);
    final fim = ini.add(const Duration(days: 1));
    final r = await db.rawQuery('''
      SELECT
        COALESCE(SUM(CASE WHEN tipo = 'entrada' THEN valor END), 0) AS entradas,
        COALESCE(SUM(CASE WHEN tipo = 'saida' THEN valor END), 0) AS saidas
      FROM movimento_caixa
      WHERE data_hora >= ? AND data_hora < ?
    ''', [ini.toIso8601String(), fim.toIso8601String()]);
    return ResumoCaixa(r.first['entradas'] as int, r.first['saidas'] as int);
  }

  Future<List<MovimentoCaixa>> movimentosDoDia(DateTime dia) async {
    final ini = DateTime(dia.year, dia.month, dia.day);
    final fim = ini.add(const Duration(days: 1));
    final r = await db.query('movimento_caixa',
        where: 'data_hora >= ? AND data_hora < ?',
        whereArgs: [ini.toIso8601String(), fim.toIso8601String()],
        orderBy: 'data_hora DESC');
    return r.map(MovimentoCaixa.fromMap).toList();
  }
}
