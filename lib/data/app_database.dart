import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Banco SQLite local do Painel 2.0 (versão 3 do esquema).
///
/// Versões: 1 = MVP atv1 · 2 = clientes · 3 = Painel 2.0 (multiusuário,
/// estoque com movimentações, caixa por sessão, livro caixa, fornecedores,
/// contas a pagar/receber, configurações da empresa).
///
/// Regras de integridade ficam no próprio banco (CHECK, NOT NULL, UNIQUE, FK)
/// e nada é apagado: registros são inativados ou estornados.
class AppDatabase {
  AppDatabase._();

  static const int versao = 4;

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

  // ---------------------------------------------------------------- esquema v3
  static const List<String> _formasVenda = [
    'dinheiro', 'pix', 'debito', 'credito', 'credito_parcelado', 'ag_pagamento',
    'misto', 'nao_informado'
  ];
  static const List<String> _formasLancamento = [
    'dinheiro', 'pix', 'debito', 'credito', 'credito_parcelado', 'ag_pagamento',
    'misto', 'boleto', 'cheque', 'boleto_parcelado', 'caixa_estoque', 'nao_informado'
  ];
  static const List<String> _destinos = [
    'fornecedor', 'desp_loja', 'dp_rh', 'mei_impostos', 'manutencao',
    'investimentos', 'pro_labore', 'caixa_estoque', 'venda', 'recebimento',
    'sangria', 'suprimento', 'estorno', 'outros'
  ];

  static String _in(List<String> v) => v.map((e) => "'$e'").join(',');

  static Future<void> criarTabelas(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE usuarios (
        id_usuario INTEGER PRIMARY KEY AUTOINCREMENT,
        nome TEXT NOT NULL CHECK (length(nome) BETWEEN 1 AND 80),
        login TEXT NOT NULL UNIQUE COLLATE NOCASE CHECK (length(login) BETWEEN 3 AND 40),
        senha_hash TEXT NOT NULL,
        salt TEXT NOT NULL,
        memoria_kb INTEGER NOT NULL,
        iteracoes INTEGER NOT NULL,
        perfil TEXT NOT NULL CHECK (perfil IN ('master','vendedor','personalizado')),
        permissoes TEXT,
        email TEXT,
        telefone TEXT,
        cargo TEXT,
        foto BLOB,
        ativo INTEGER NOT NULL DEFAULT 1 CHECK (ativo IN (0,1)),
        tentativas_falhas INTEGER NOT NULL DEFAULT 0,
        bloqueado_ate TEXT,
        ultimo_acesso TEXT,
        criado_em TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE empresa_config (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        nome TEXT NOT NULL DEFAULT 'Aviário Bom Jesus',
        cnpj TEXT,
        endereco TEXT,
        telefone TEXT,
        logo BLOB,
        meta_mensal INTEGER NOT NULL DEFAULT 0 CHECK (meta_mensal >= 0),
        retirada_por TEXT NOT NULL DEFAULT 'custo' CHECK (retirada_por IN ('custo','venda')),
        alerta_validade_dias INTEGER NOT NULL DEFAULT 30 CHECK (alerta_validade_dias BETWEEN 1 AND 365),
        taxa_debito REAL NOT NULL DEFAULT 0,
        taxa_credito REAL NOT NULL DEFAULT 0,
        taxa_parcelado REAL NOT NULL DEFAULT 0,
        prazo_credito_dias INTEGER NOT NULL DEFAULT 30,
        limite_desconto_vendedor REAL NOT NULL DEFAULT 10,
        dias_recompra INTEGER NOT NULL DEFAULT 30
      )
    ''');
    await db.insert('empresa_config', {'id': 1});

    await db.execute('''
      CREATE TABLE auditoria (
        id_auditoria INTEGER PRIMARY KEY AUTOINCREMENT,
        id_usuario INTEGER,
        acao TEXT NOT NULL,
        detalhe TEXT,
        data_hora TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE produto (
        id_produto INTEGER PRIMARY KEY AUTOINCREMENT,
        nome TEXT NOT NULL CHECK (length(nome) BETWEEN 1 AND 80),
        categoria TEXT NOT NULL DEFAULT 'outros' CHECK (categoria IN
          ('racao','semente','acessorio','gaiola','veterinario','outros')),
        subcategoria TEXT,
        especie TEXT CHECK (especie IS NULL OR especie IN ('caes','gatos','passaros','outros')),
        marca TEXT,
        forma_venda TEXT NOT NULL DEFAULT 'und_pct' CHECK (forma_venda IN ('granel','und_pct','fardo','diversos')),
        codigo_barras TEXT,
        preco_custo INTEGER NOT NULL DEFAULT 0 CHECK (preco_custo >= 0),
        preco_venda INTEGER NOT NULL CHECK (preco_venda >= 0),
        quantidade_estoque REAL NOT NULL DEFAULT 0 CHECK (quantidade_estoque >= 0),
        estoque_minimo REAL NOT NULL DEFAULT 0 CHECK (estoque_minimo >= 0),
        estoque_maximo REAL,
        localizacao TEXT,
        data_validade TEXT,
        foto BLOB,
        cadastro_incompleto INTEGER NOT NULL DEFAULT 0 CHECK (cadastro_incompleto IN (0,1)),
        ativo INTEGER NOT NULL DEFAULT 1 CHECK (ativo IN (0,1)),
        criado_em TEXT,
        departamento TEXT,
        id_fornecedor INTEGER REFERENCES fornecedor(id_fornecedor)
      )
    ''');
    await db.execute(
        'CREATE UNIQUE INDEX ux_produto_nome_ativo ON produto(lower(nome), forma_venda) WHERE ativo = 1');
    await db.execute(
        'CREATE UNIQUE INDEX ux_produto_barras ON produto(codigo_barras) WHERE codigo_barras IS NOT NULL AND ativo = 1');
    await db.execute('CREATE INDEX ix_produto_validade ON produto(data_validade)');

    await db.execute('''
      CREATE TABLE produto_sinonimo (
        texto TEXT PRIMARY KEY,
        id_produto INTEGER NOT NULL REFERENCES produto(id_produto)
      )
    ''');

    await db.execute('''
      CREATE TABLE movimento_estoque (
        id_movimento INTEGER PRIMARY KEY AUTOINCREMENT,
        id_produto INTEGER NOT NULL REFERENCES produto(id_produto),
        tipo TEXT NOT NULL CHECK (tipo IN ('inicial','venda','compra','ajuste','perda','vencido','retirada','cancelamento')),
        quantidade REAL NOT NULL,
        saldo REAL NOT NULL,
        custo_unitario INTEGER NOT NULL DEFAULT 0,
        motivo TEXT,
        origem TEXT,
        id_origem INTEGER,
        id_usuario INTEGER,
        data_hora TEXT NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX ix_mov_estoque_prod ON movimento_estoque(id_produto, data_hora)');

    await db.execute('''
      CREATE TABLE cliente (
        id_cliente INTEGER PRIMARY KEY AUTOINCREMENT,
        nome TEXT NOT NULL CHECK (length(nome) BETWEEN 1 AND 80),
        telefone TEXT CHECK (telefone IS NULL OR length(telefone) BETWEEN 8 AND 20),
        observacao TEXT CHECK (observacao IS NULL OR length(observacao) <= 120),
        nascimento TEXT,
        documento TEXT,
        endereco TEXT,
        animais TEXT,
        limite_credito INTEGER NOT NULL DEFAULT 0 CHECK (limite_credito >= 0),
        consente_contato INTEGER NOT NULL DEFAULT 0 CHECK (consente_contato IN (0,1)),
        foto BLOB,
        ativo INTEGER NOT NULL DEFAULT 1 CHECK (ativo IN (0,1)),
        criado_em TEXT NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX ix_cliente_nome ON cliente(nome)');

    await db.execute('''
      CREATE TABLE fornecedor (
        id_fornecedor INTEGER PRIMARY KEY AUTOINCREMENT,
        nome TEXT NOT NULL CHECK (length(nome) BETWEEN 1 AND 80),
        documento TEXT,
        contato TEXT,
        telefone TEXT,
        email TEXT,
        cidade TEXT,
        prazo_entrega_dias INTEGER,
        condicao_pagamento TEXT,
        pix TEXT,
        observacao TEXT,
        ativo INTEGER NOT NULL DEFAULT 1 CHECK (ativo IN (0,1)),
        criado_em TEXT NOT NULL,
        apelido TEXT
      )
    ''');
    await db.execute(
        'CREATE UNIQUE INDEX ux_fornecedor_nome ON fornecedor(lower(nome)) WHERE ativo = 1');

    await db.execute('''
      CREATE TABLE caixa_sessao (
        id_caixa INTEGER PRIMARY KEY AUTOINCREMENT,
        id_usuario INTEGER NOT NULL REFERENCES usuarios(id_usuario),
        abertura TEXT NOT NULL,
        fechamento TEXT,
        valor_inicial INTEGER NOT NULL DEFAULT 0 CHECK (valor_inicial >= 0),
        valor_contado INTEGER,
        valor_esperado INTEGER,
        diferenca INTEGER,
        status TEXT NOT NULL DEFAULT 'aberto' CHECK (status IN ('aberto','fechado'))
      )
    ''');

    await db.execute('''
      CREATE TABLE venda (
        id_venda INTEGER PRIMARY KEY AUTOINCREMENT,
        data_hora TEXT NOT NULL,
        sem_hora INTEGER NOT NULL DEFAULT 0 CHECK (sem_hora IN (0,1)),
        forma_pagamento TEXT NOT NULL CHECK (forma_pagamento IN (${_in(_formasVenda)})),
        status_pagamento TEXT NOT NULL DEFAULT 'finalizado' CHECK (status_pagamento IN ('finalizado','aguardando','em_debito')),
        valor_bruto INTEGER NOT NULL DEFAULT 0 CHECK (valor_bruto >= 0),
        desconto INTEGER NOT NULL DEFAULT 0 CHECK (desconto >= 0),
        valor_total INTEGER NOT NULL CHECK (valor_total >= 0),
        lucro_total INTEGER NOT NULL DEFAULT 0,
        status TEXT NOT NULL DEFAULT 'concluida' CHECK (status IN ('concluida','cancelada')),
        id_cliente INTEGER REFERENCES cliente(id_cliente),
        nome_cliente_livre TEXT,
        id_usuario INTEGER,
        id_caixa INTEGER REFERENCES caixa_sessao(id_caixa),
        origem TEXT NOT NULL DEFAULT 'app' CHECK (origem IN ('app','importacao')),
        observacao TEXT
      )
    ''');
    await db.execute('CREATE INDEX ix_venda_data ON venda(data_hora)');
    await db.execute('CREATE INDEX ix_venda_cliente ON venda(id_cliente)');

    await db.execute('''
      CREATE TABLE item_venda (
        id_item INTEGER PRIMARY KEY AUTOINCREMENT,
        id_venda INTEGER NOT NULL REFERENCES venda(id_venda),
        id_produto INTEGER REFERENCES produto(id_produto),
        descricao TEXT NOT NULL,
        forma_venda TEXT NOT NULL DEFAULT 'und_pct',
        quantidade REAL NOT NULL CHECK (quantidade > 0),
        preco_unitario INTEGER NOT NULL CHECK (preco_unitario >= 0),
        custo_unitario INTEGER NOT NULL DEFAULT 0 CHECK (custo_unitario >= 0),
        subtotal INTEGER NOT NULL CHECK (subtotal >= 0)
      )
    ''');
    await db.execute('CREATE INDEX ix_item_venda ON item_venda(id_venda)');

    await db.execute('''
      CREATE TABLE venda_pagamento (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        id_venda INTEGER NOT NULL REFERENCES venda(id_venda),
        forma TEXT NOT NULL CHECK (forma IN (${_in(_formasVenda)})),
        valor INTEGER NOT NULL CHECK (valor > 0)
      )
    ''');

    await db.execute('''
      CREATE TABLE conta (
        id_conta INTEGER PRIMARY KEY AUTOINCREMENT,
        tipo TEXT NOT NULL CHECK (tipo IN ('pagar','receber')),
        descricao TEXT NOT NULL CHECK (length(descricao) BETWEEN 1 AND 120),
        id_cliente INTEGER REFERENCES cliente(id_cliente),
        id_fornecedor INTEGER REFERENCES fornecedor(id_fornecedor),
        destino TEXT,
        valor INTEGER NOT NULL CHECK (valor > 0),
        valor_pago INTEGER NOT NULL DEFAULT 0 CHECK (valor_pago >= 0),
        vencimento TEXT NOT NULL,
        data_pagamento TEXT,
        parcela TEXT,
        forma_prevista TEXT,
        status TEXT NOT NULL DEFAULT 'aberta' CHECK (status IN ('aberta','paga','cancelada')),
        origem TEXT,
        id_origem INTEGER,
        recorrente INTEGER NOT NULL DEFAULT 0 CHECK (recorrente IN (0,1)),
        observacao TEXT,
        criado_em TEXT NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX ix_conta_venc ON conta(status, vencimento)');

    await db.execute('''
      CREATE TABLE movimento_caixa (
        id_movimento INTEGER PRIMARY KEY AUTOINCREMENT,
        tipo TEXT NOT NULL CHECK (tipo IN ('entrada','saida')),
        valor INTEGER NOT NULL CHECK (valor > 0),
        descricao TEXT NOT NULL CHECK (length(descricao) BETWEEN 1 AND 120),
        forma_pagamento TEXT NOT NULL CHECK (forma_pagamento IN (${_in(_formasLancamento)})),
        destino TEXT CHECK (destino IS NULL OR destino IN (${_in(_destinos)})),
        data_hora TEXT NOT NULL,
        id_venda INTEGER REFERENCES venda(id_venda),
        id_conta INTEGER REFERENCES conta(id_conta),
        id_caixa INTEGER REFERENCES caixa_sessao(id_caixa),
        id_fornecedor INTEGER REFERENCES fornecedor(id_fornecedor),
        id_usuario INTEGER,
        origem TEXT NOT NULL DEFAULT 'app' CHECK (origem IN ('app','importacao')),
        observacao TEXT,
        id_referencia INTEGER
      )
    ''');
    await db.execute('CREATE INDEX ix_movimento_data ON movimento_caixa(data_hora)');

    await db.execute('''
      CREATE TABLE entrada_mercadoria (
        id_entrada INTEGER PRIMARY KEY AUTOINCREMENT,
        id_fornecedor INTEGER REFERENCES fornecedor(id_fornecedor),
        data_hora TEXT NOT NULL,
        valor_total INTEGER NOT NULL CHECK (valor_total >= 0),
        frete INTEGER NOT NULL DEFAULT 0,
        documento TEXT,
        observacao TEXT,
        id_usuario INTEGER
      )
    ''');
    await db.execute('''
      CREATE TABLE entrada_item (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        id_entrada INTEGER NOT NULL REFERENCES entrada_mercadoria(id_entrada),
        id_produto INTEGER NOT NULL REFERENCES produto(id_produto),
        quantidade REAL NOT NULL CHECK (quantidade > 0),
        custo_unitario INTEGER NOT NULL CHECK (custo_unitario >= 0),
        validade TEXT
      )
    ''');
  }

  // --------------------------------------------------------------- migrações
  /// Migrações versionadas que preservam os dados de quem já usa o app.
  static Future<void> migrar(Database db, int de, int para) async {
    if (de < 2) await _v1ParaV2(db);
    if (de < 3) await _v2ParaV3(db);
    if (de < 4) await _v3ParaV4(db);
  }

  static Future<void> _v1ParaV2(Database db) async {
    await db.execute('''
      CREATE TABLE cliente (
        id_cliente INTEGER PRIMARY KEY AUTOINCREMENT,
        nome TEXT NOT NULL, telefone TEXT, observacao TEXT,
        ativo INTEGER NOT NULL DEFAULT 1, criado_em TEXT NOT NULL)
    ''');
    await db.execute('ALTER TABLE venda ADD COLUMN id_cliente INTEGER');
  }

  /// v2 → v3: renomeia as tabelas antigas, cria o esquema novo, copia os
  /// dados mapeando colunas e remove as antigas. Chaves estrangeiras são
  /// verificadas só no fim da transação (defer_foreign_keys).
  /// v4 (melhorias pedidas pelo cliente em 06/12/2026): departamento e
  /// fornecedor no produto, apelido do fornecedor, dias do aviso de
  /// recompra e devolução de sangria (referência entre movimentos).
  static Future<void> _v3ParaV4(Database db) async {
    Future<void> coluna(String tabela, String nome, String ddl) async {
      final cols = await db.rawQuery('PRAGMA table_info($tabela)');
      if (cols.any((c) => c['name'] == nome)) return;
      await db.execute('ALTER TABLE $tabela ADD COLUMN $nome $ddl');
    }

    await coluna('produto', 'departamento', 'TEXT');
    await coluna('produto', 'id_fornecedor', 'INTEGER REFERENCES fornecedor(id_fornecedor)');
    await coluna('fornecedor', 'apelido', 'TEXT');
    await coluna('empresa_config', 'dias_recompra', 'INTEGER NOT NULL DEFAULT 30');
    await coluna('movimento_caixa', 'id_referencia', 'INTEGER');
  }

  static Future<void> _v2ParaV3(Database db) async {
    await db.execute('PRAGMA defer_foreign_keys = ON');
    await db.execute('PRAGMA legacy_alter_table = ON');
    for (final ix in [
      'ux_produto_nome_ativo', 'ix_produto_validade', 'ix_movimento_data',
      'ix_cliente_nome', 'ix_venda_cliente'
    ]) {
      await db.execute('DROP INDEX IF EXISTS $ix');
    }
    const antigas = ['usuario', 'produto', 'cliente', 'venda', 'item_venda', 'movimento_caixa'];
    for (final t in antigas) {
      await db.execute('ALTER TABLE $t RENAME TO ${t}_v2');
    }
    await db.execute('PRAGMA legacy_alter_table = OFF');

    await criarTabelas(db);
    final agora = DateTime.now().toIso8601String();

    // Usuário único da v2 vira o administrador master "admin".
    final u = await db.query('usuario_v2', limit: 1);
    if (u.isNotEmpty) {
      await db.insert('usuarios', {
        'nome': 'Administrador',
        'login': 'admin',
        'senha_hash': u.first['senha_hash'],
        'salt': u.first['salt'],
        'memoria_kb': u.first['memoria_kb'],
        'iteracoes': u.first['iteracoes'],
        'perfil': 'master',
        'criado_em': agora,
      });
    }

    String fv(String? un) => switch (un) { 'kg' => 'granel', 'sc' => 'fardo', _ => 'und_pct' };
    for (final r in await db.query('produto_v2')) {
      await db.insert('produto', {
        'id_produto': r['id_produto'],
        'nome': r['nome'],
        'categoria': r['categoria'],
        'forma_venda': fv(r['unidade'] as String?),
        'preco_custo': r['preco_custo'],
        'preco_venda': r['preco_venda'],
        'quantidade_estoque': r['quantidade_estoque'],
        'estoque_minimo': r['estoque_minimo'],
        'data_validade': r['data_validade'],
        'ativo': r['ativo'],
        'criado_em': agora,
      });
    }
    for (final r in await db.query('cliente_v2')) {
      await db.insert('cliente', {
        'id_cliente': r['id_cliente'],
        'nome': r['nome'],
        'telefone': r['telefone'],
        'observacao': r['observacao'],
        'ativo': r['ativo'],
        'criado_em': r['criado_em'],
      });
    }
    for (final r in await db.query('venda_v2')) {
      await db.insert('venda', {
        'id_venda': r['id_venda'],
        'data_hora': r['data_hora'],
        'forma_pagamento': r['forma_pagamento'],
        'status_pagamento': 'finalizado',
        'valor_bruto': r['valor_total'],
        'valor_total': r['valor_total'],
        'lucro_total': r['lucro_total'],
        'status': r['status'],
        'id_cliente': r['id_cliente'],
      });
    }
    for (final r in await db.rawQuery(
        'SELECT i.*, p.nome AS nome FROM item_venda_v2 i LEFT JOIN produto_v2 p ON p.id_produto = i.id_produto')) {
      await db.insert('item_venda', {
        'id_item': r['id_item'],
        'id_venda': r['id_venda'],
        'id_produto': r['id_produto'],
        'descricao': r['nome'] ?? 'Produto',
        'quantidade': r['quantidade'],
        'preco_unitario': r['preco_unitario'],
        'custo_unitario': r['custo_unitario'],
        'subtotal': r['subtotal'],
      });
    }
    for (final r in await db.query('movimento_caixa_v2')) {
      final venda = r['id_venda'] != null;
      final entrada = r['tipo'] == 'entrada';
      await db.insert('movimento_caixa', {
        'id_movimento': r['id_movimento'],
        'tipo': r['tipo'],
        'valor': r['valor'],
        'descricao': r['descricao'],
        'forma_pagamento': r['forma_pagamento'],
        'destino': venda ? (entrada ? 'venda' : 'estorno') : 'outros',
        'data_hora': r['data_hora'],
        'id_venda': r['id_venda'],
      });
    }
    for (final t in ['item_venda', 'movimento_caixa', 'venda', 'cliente', 'produto', 'usuario']) {
      await db.execute('DROP TABLE ${t}_v2');
    }
  }
}
