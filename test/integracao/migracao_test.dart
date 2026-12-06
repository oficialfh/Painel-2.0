import 'package:atv1/data/app_database.dart';
import 'package:atv1/services/auth_service.dart';
import 'package:atv1/services/sessao.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers.dart';

/// Esquema da versão 2 (atv1 entregue à faculdade), para testar a migração.
const _v2 = [
  '''CREATE TABLE usuario (id INTEGER PRIMARY KEY CHECK (id = 1), senha_hash TEXT NOT NULL, salt TEXT NOT NULL,
     memoria_kb INTEGER NOT NULL, iteracoes INTEGER NOT NULL, tentativas_falhas INTEGER NOT NULL DEFAULT 0, bloqueado_ate TEXT)''',
  '''CREATE TABLE produto (id_produto INTEGER PRIMARY KEY AUTOINCREMENT, nome TEXT NOT NULL, categoria TEXT NOT NULL,
     unidade TEXT NOT NULL, preco_custo INTEGER NOT NULL, preco_venda INTEGER NOT NULL,
     quantidade_estoque INTEGER NOT NULL DEFAULT 0, estoque_minimo INTEGER NOT NULL DEFAULT 0, data_validade TEXT,
     ativo INTEGER NOT NULL DEFAULT 1)''',
  'CREATE UNIQUE INDEX ux_produto_nome_ativo ON produto(lower(nome)) WHERE ativo = 1',
  '''CREATE TABLE cliente (id_cliente INTEGER PRIMARY KEY AUTOINCREMENT, nome TEXT NOT NULL, telefone TEXT,
     observacao TEXT, ativo INTEGER NOT NULL DEFAULT 1, criado_em TEXT NOT NULL)''',
  'CREATE INDEX ix_cliente_nome ON cliente(nome)',
  '''CREATE TABLE venda (id_venda INTEGER PRIMARY KEY AUTOINCREMENT, data_hora TEXT NOT NULL, forma_pagamento TEXT NOT NULL,
     valor_total INTEGER NOT NULL, lucro_total INTEGER NOT NULL, status TEXT NOT NULL DEFAULT 'concluida',
     id_cliente INTEGER REFERENCES cliente(id_cliente))''',
  '''CREATE TABLE item_venda (id_item INTEGER PRIMARY KEY AUTOINCREMENT, id_venda INTEGER NOT NULL REFERENCES venda(id_venda),
     id_produto INTEGER NOT NULL REFERENCES produto(id_produto), quantidade INTEGER NOT NULL, preco_unitario INTEGER NOT NULL,
     custo_unitario INTEGER NOT NULL, subtotal INTEGER NOT NULL, UNIQUE (id_venda, id_produto))''',
  '''CREATE TABLE movimento_caixa (id_movimento INTEGER PRIMARY KEY AUTOINCREMENT, tipo TEXT NOT NULL, valor INTEGER NOT NULL,
     descricao TEXT NOT NULL, forma_pagamento TEXT NOT NULL, data_hora TEXT NOT NULL, id_venda INTEGER REFERENCES venda(id_venda))''',
  'CREATE INDEX ix_movimento_data ON movimento_caixa(data_hora)',
];

void main() {
  test('migração v2 → v3 preserva usuário, produtos, clientes, vendas e caixa', () async {
    sqfliteFfiInit();
    // Hash real da senha "senha123" com os parâmetros de teste.
    final tmp = await abrirBancoTeste();
    await AuthService(tmp, parametros: hashTeste).criarUsuario(nome: 'Temp', login: 'temp', senha: 'senha123');
    final hash = (await tmp.query('usuarios')).first;
    await tmp.close();

    final caminho = '${DateTime.now().microsecondsSinceEpoch}_mig.db';
    final f = databaseFactoryFfi;
    final v2 = await f.openDatabase(caminho,
        options: OpenDatabaseOptions(
            version: 2,
            onCreate: (db, _) async {
              for (final s in _v2) {
                await db.execute(s);
              }
            }));
    await v2.insert('usuario', {
      'id': 1, 'senha_hash': hash['senha_hash'], 'salt': hash['salt'],
      'memoria_kb': hash['memoria_kb'], 'iteracoes': hash['iteracoes'],
    });
    await v2.insert('produto', {
      'nome': 'Ração calopsita 1 kg', 'categoria': 'racao', 'unidade': 'kg',
      'preco_custo': 2000, 'preco_venda': 2990, 'quantidade_estoque': 8, 'estoque_minimo': 2,
    });
    await v2.insert('cliente', {'nome': 'Seu João', 'telefone': '41999990000', 'criado_em': '2026-01-01T10:00:00'});
    await v2.insert('venda', {
      'data_hora': '2026-02-01T10:00:00', 'forma_pagamento': 'pix', 'valor_total': 5980, 'lucro_total': 1980, 'id_cliente': 1,
    });
    await v2.insert('item_venda', {
      'id_venda': 1, 'id_produto': 1, 'quantidade': 2, 'preco_unitario': 2990, 'custo_unitario': 2000, 'subtotal': 5980,
    });
    await v2.insert('movimento_caixa', {
      'tipo': 'entrada', 'valor': 5980, 'descricao': 'Venda #1', 'forma_pagamento': 'pix',
      'data_hora': '2026-02-01T10:00:00', 'id_venda': 1,
    });
    await v2.close();

    final v3 = await f.openDatabase(caminho,
        options: OpenDatabaseOptions(
            version: AppDatabase.versao, onConfigure: AppDatabase.configurar, onUpgrade: AppDatabase.migrar));
    final p = (await v3.query('produto')).single;
    expect(p['forma_venda'], 'granel');
    expect((p['quantidade_estoque'] as num).toDouble(), 8);
    final v = (await v3.query('venda')).single;
    expect(v['status_pagamento'], 'finalizado');
    expect((await v3.query('item_venda')).single['descricao'], 'Ração calopsita 1 kg');
    expect((await v3.query('movimento_caixa')).single['destino'], 'venda');
    expect((await v3.query('cliente')).single['nome'], 'Seu João');
    expect((await v3.rawQuery('PRAGMA foreign_key_check')), isEmpty);
    final tabelas = (await v3.rawQuery("SELECT name FROM sqlite_master WHERE type='table'")).map((r) => r['name']);
    expect(tabelas.where((t) => t.toString().endsWith('_v2')), isEmpty);
    // A senha antiga continua valendo, agora com o login "admin" (master).
    final s = Sessao();
    expect(await AuthService(v3, parametros: hashTeste).entrar('admin', 'senha123', s), ResultadoLogin.sucesso);
    expect(s.master, isTrue);
    await v3.close();
    await f.deleteDatabase(caminho);
  });
}
