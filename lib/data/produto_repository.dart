import 'package:sqflite/sqflite.dart';

import '../models/produto.dart';
import '../utils/formatters.dart';

class NomeDuplicadoException implements Exception {
  @override
  String toString() => 'Já existe um produto ativo com esse nome.';
}

/// Acesso aos produtos. Usa SEMPRE consultas parametrizadas (whereArgs),
/// nunca concatenação de texto do usuário em SQL (OWASP A03).
class ProdutoRepository {
  final Database db;
  ProdutoRepository(this.db);

  Future<Produto> inserir(Produto p) async {
    try {
      final id = await db.insert('produto', p.toMap());
      return p.copyWith(id: id);
    } on DatabaseException catch (e) {
      if (e.isUniqueConstraintError()) throw NomeDuplicadoException();
      rethrow;
    }
  }

  Future<void> atualizar(Produto p) async {
    try {
      await db.update('produto', p.toMap(),
          where: 'id_produto = ?', whereArgs: [p.id]);
    } on DatabaseException catch (e) {
      if (e.isUniqueConstraintError()) throw NomeDuplicadoException();
      rethrow;
    }
  }

  /// Produtos com histórico não são excluídos: apenas desativados.
  Future<void> desativar(int id) => db.update('produto', {'ativo': 0},
      where: 'id_produto = ?', whereArgs: [id]);

  Future<Produto?> buscarPorId(int id) async {
    final r = await db.query('produto',
        where: 'id_produto = ?', whereArgs: [id], limit: 1);
    return r.isEmpty ? null : Produto.fromMap(r.first);
  }

  Future<List<Produto>> listarAtivos({String filtro = ''}) async {
    final f = filtro.trim();
    final r = await db.query(
      'produto',
      where: f.isEmpty ? 'ativo = 1' : 'ativo = 1 AND nome LIKE ? ESCAPE \'\\\'',
      whereArgs: f.isEmpty ? null : ['%${_escaparLike(f)}%'],
      orderBy: 'nome COLLATE NOCASE',
    );
    return r.map(Produto.fromMap).toList();
  }

  Future<List<Produto>> estoqueBaixo() async {
    final r = await db.query('produto',
        where: 'ativo = 1 AND quantidade_estoque <= estoque_minimo',
        orderBy: 'quantidade_estoque - estoque_minimo, nome COLLATE NOCASE');
    return r.map(Produto.fromMap).toList();
  }

  Future<List<Produto>> vencendo(DateTime hoje, {int dias = 30}) async {
    final limite = Fmt.iso(hoje.add(Duration(days: dias)));
    final r = await db.query('produto',
        where: 'ativo = 1 AND data_validade IS NOT NULL AND data_validade <= ?',
        whereArgs: [limite],
        orderBy: 'data_validade');
    return r.map(Produto.fromMap).toList();
  }

  static String _escaparLike(String s) => s
      .replaceAll('\\', '\\\\')
      .replaceAll('%', '\\%')
      .replaceAll('_', '\\_');
}
