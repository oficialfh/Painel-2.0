import 'package:sqflite/sqflite.dart';

import '../models/cliente.dart';
import '../models/venda.dart';

/// Acesso aos clientes e ao histórico de compras (consultas parametrizadas).
class ClienteRepository {
  final Database db;
  ClienteRepository(this.db);

  Future<Cliente> inserir(Cliente c) async {
    final id = await db.insert('cliente', c.toMap());
    return c.copyWith(id: id);
  }

  Future<void> atualizar(Cliente c) => db.update('cliente', c.toMap(),
      where: 'id_cliente = ?', whereArgs: [c.id]);

  /// Clientes com compras não são apagados: apenas desativados.
  Future<void> desativar(int id) => db.update('cliente', {'ativo': 0},
      where: 'id_cliente = ?', whereArgs: [id]);

  Future<List<Cliente>> listarAtivos({String filtro = ''}) async {
    final f = filtro.trim();
    final r = await db.query(
      'cliente',
      where: f.isEmpty
          ? 'ativo = 1'
          : 'ativo = 1 AND (nome LIKE ? ESCAPE \'\\\' OR telefone LIKE ? ESCAPE \'\\\')',
      whereArgs: f.isEmpty ? null : ['%${_escapar(f)}%', '%${_escapar(f)}%'],
      orderBy: 'nome COLLATE NOCASE',
    );
    return r.map(Cliente.fromMap).toList();
  }

  Future<ResumoCliente> resumo(int idCliente) async {
    final r = await db.rawQuery('''
      SELECT COUNT(*) AS compras,
             COALESCE(SUM(valor_total), 0) AS total,
             MAX(data_hora) AS ultima
      FROM venda
      WHERE id_cliente = ? AND status = 'concluida'
    ''', [idCliente]);
    final linha = r.first;
    return ResumoCliente(
      linha['compras'] as int,
      linha['total'] as int,
      linha['ultima'] == null ? null : DateTime.parse(linha['ultima'] as String),
    );
  }

  Future<List<Venda>> historico(int idCliente, {int limite = 30}) async {
    final r = await db.query('venda',
        where: 'id_cliente = ?',
        whereArgs: [idCliente],
        orderBy: 'data_hora DESC',
        limit: limite);
    return r.map(Venda.fromMap).toList();
  }

  static String _escapar(String s) => s
      .replaceAll('\\', '\\\\')
      .replaceAll('%', '\\%')
      .replaceAll('_', '\\_');
}
