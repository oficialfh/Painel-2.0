import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Abre e cria o banco SQLite local (embarcado, offline).
/// As restrições CHECK/NOT NULL/UNIQUE/FK garantem a integridade mesmo que
/// uma validação de tela seja burlada (RNF02).
class AppDatabase {
  AppDatabase._();

  static const int versao = 2;

  static Future<Database> abrir({String nomeArquivo = 'atv1.db'}) async {
    final dir = await getDatabasesPath();
    return openDatabase(
      p.join(dir, nomeArquivo),
      version: versao,
      onConfigure: configurar,
      onCreate: (db, _) => criarTabelas(db),
      onUpgrade: migrar,
    );
  }

  static Future<void> configurar(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
  }

  static Future<void> criarTabelas(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE usuario (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        senha_hash TEXT NOT NULL,
        salt TEXT NOT NULL,
        memoria_kb INTEGER NOT NULL,
        iteracoes INTEGER NOT NULL,
        tentativas_falhas INTEGER NOT NULL DEFAULT 0,
        bloqueado_ate TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE produto (
        id_produto INTEGER PRIMARY KEY AUTOINCREMENT,
        nome TEXT NOT NULL CHECK (length(nome) BETWEEN 1 AND 80),
        categoria TEXT NOT NULL CHECK (categoria IN
          ('racao','semente','acessorio','gaiola','veterinario','outros')),
        unidade TEXT NOT NULL CHECK (unidade IN ('un','kg','pct','sc')),
        preco_custo INTEGER NOT NULL CHECK (preco_custo > 0),
        preco_venda INTEGER NOT NULL CHECK (preco_venda > 0),
        quantidade_estoque INTEGER NOT NULL DEFAULT 0 CHECK (quantidade_estoque >= 0),
        estoque_minimo INTEGER NOT NULL DEFAULT 0 CHECK (estoque_minimo >= 0),
        data_validade TEXT,
        ativo INTEGER NOT NULL DEFAULT 1 CHECK (ativo IN (0,1))
      )
    ''');
    // Nome único entre produtos ativos.
    await db.execute(
        'CREATE UNIQUE INDEX ux_produto_nome_ativo ON produto(lower(nome)) WHERE ativo = 1');
    await db.execute('CREATE INDEX ix_produto_validade ON produto(data_validade)');

    await _criarTabelaCliente(db);

    await db.execute('''
      CREATE TABLE venda (
        id_venda INTEGER PRIMARY KEY AUTOINCREMENT,
        data_hora TEXT NOT NULL,
        forma_pagamento TEXT NOT NULL CHECK (forma_pagamento IN
          ('dinheiro','pix','debito','credito')),
        valor_total INTEGER NOT NULL CHECK (valor_total > 0),
        lucro_total INTEGER NOT NULL,
        status TEXT NOT NULL DEFAULT 'concluida' CHECK (status IN ('concluida','cancelada')),
        id_cliente INTEGER REFERENCES cliente(id_cliente)
      )
    ''');
    await db.execute('CREATE INDEX ix_venda_cliente ON venda(id_cliente)');

    await db.execute('''
      CREATE TABLE item_venda (
        id_item INTEGER PRIMARY KEY AUTOINCREMENT,
        id_venda INTEGER NOT NULL REFERENCES venda(id_venda),
        id_produto INTEGER NOT NULL REFERENCES produto(id_produto),
        quantidade INTEGER NOT NULL CHECK (quantidade > 0),
        preco_unitario INTEGER NOT NULL CHECK (preco_unitario > 0),
        custo_unitario INTEGER NOT NULL CHECK (custo_unitario > 0),
        subtotal INTEGER NOT NULL CHECK (subtotal > 0),
        UNIQUE (id_venda, id_produto)
      )
    ''');

    await db.execute('''
      CREATE TABLE movimento_caixa (
        id_movimento INTEGER PRIMARY KEY AUTOINCREMENT,
        tipo TEXT NOT NULL CHECK (tipo IN ('entrada','saida')),
        valor INTEGER NOT NULL CHECK (valor > 0),
        descricao TEXT NOT NULL CHECK (length(descricao) BETWEEN 1 AND 120),
        forma_pagamento TEXT NOT NULL CHECK (forma_pagamento IN
          ('dinheiro','pix','debito','credito')),
        data_hora TEXT NOT NULL,
        id_venda INTEGER REFERENCES venda(id_venda)
      )
    ''');
    await db.execute(
        'CREATE INDEX ix_movimento_data ON movimento_caixa(data_hora)');
  }

  /// Migrações versionadas: preservam os dados de quem já usa o app.
  /// v2 (rodada 1): cadastro de clientes e vínculo opcional da venda ao cliente.
  static Future<void> migrar(Database db, int de, int para) async {
    if (de < 2) {
      await _criarTabelaCliente(db);
      await db.execute(
          'ALTER TABLE venda ADD COLUMN id_cliente INTEGER REFERENCES cliente(id_cliente)');
      await db.execute('CREATE INDEX ix_venda_cliente ON venda(id_cliente)');
    }
  }

  static Future<void> _criarTabelaCliente(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE cliente (
        id_cliente INTEGER PRIMARY KEY AUTOINCREMENT,
        nome TEXT NOT NULL CHECK (length(nome) BETWEEN 1 AND 80),
        telefone TEXT CHECK (telefone IS NULL OR length(telefone) BETWEEN 8 AND 20),
        observacao TEXT CHECK (observacao IS NULL OR length(observacao) <= 120),
        ativo INTEGER NOT NULL DEFAULT 1 CHECK (ativo IN (0,1)),
        criado_em TEXT NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX ix_cliente_nome ON cliente(nome)');
  }
}
