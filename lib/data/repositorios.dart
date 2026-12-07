import 'dart:typed_data';

import 'package:sqflite/sqflite.dart';

import '../models/enums.dart';
import '../models/modelos.dart';
import '../services/sessao.dart';
import '../utils/formatters.dart';
import '../utils/validators.dart';

/// Erro de regra de negócio com mensagem pronta para o usuário.
class RegraException implements Exception {
  final String mensagem;
  RegraException(this.mensagem);
  @override
  String toString() => mensagem;
}

class EstoqueInsuficienteException extends RegraException {
  EstoqueInsuficienteException(String produto, double disponivel)
      : super('Estoque insuficiente: restam ${Fmt.qtd(disponivel)} de $produto. Diminua a quantidade.');
}

String _escLike(String s) => s.replaceAll('\\', '\\\\').replaceAll('%', '\\%').replaceAll('_', '\\_');

/// Base com acesso ao banco, à sessão e ao relógio (injetável nos testes).
abstract class _Base {
  final Database db;
  final Sessao sessao;
  final DateTime Function() agora;
  _Base(this.db, this.sessao, this.agora);

  Future<void> auditar(DatabaseExecutor ex, String acao, String detalhe) => ex.insert('auditoria', {
        'id_usuario': sessao.idUsuario,
        'acao': acao,
        'detalhe': detalhe,
        'data_hora': agora().toIso8601String(),
      });
}

// ==================================================================== CONFIG
class EmpresaConfig {
  final String nome;
  final String? cnpj;
  final String? endereco;
  final String? telefone;
  final Uint8List? logo;
  final int metaMensal;
  final String retiradaPor;
  final int alertaValidadeDias;
  final double taxaDebito;
  final double taxaCredito;
  final double taxaParcelado;
  final int prazoCreditoDias;
  final double limiteDescontoVendedor;
  final int diasRecompra;

  const EmpresaConfig({
    this.nome = 'Aviário Bom Jesus',
    this.cnpj,
    this.endereco,
    this.telefone,
    this.logo,
    this.metaMensal = 0,
    this.retiradaPor = 'custo',
    this.alertaValidadeDias = 30,
    this.taxaDebito = 0,
    this.taxaCredito = 0,
    this.taxaParcelado = 0,
    this.prazoCreditoDias = 30,
    this.limiteDescontoVendedor = 10,
    this.diasRecompra = 30,
  });

  factory EmpresaConfig.fromMap(Map<String, Object?> m) => EmpresaConfig(
        nome: m['nome'] as String,
        cnpj: m['cnpj'] as String?,
        endereco: m['endereco'] as String?,
        telefone: m['telefone'] as String?,
        logo: m['logo'] as Uint8List?,
        metaMensal: (m['meta_mensal'] as num).toInt(),
        retiradaPor: m['retirada_por'] as String,
        alertaValidadeDias: (m['alerta_validade_dias'] as num).toInt(),
        taxaDebito: (m['taxa_debito'] as num).toDouble(),
        taxaCredito: (m['taxa_credito'] as num).toDouble(),
        taxaParcelado: (m['taxa_parcelado'] as num).toDouble(),
        prazoCreditoDias: (m['prazo_credito_dias'] as num).toInt(),
        limiteDescontoVendedor: (m['limite_desconto_vendedor'] as num).toDouble(),
        diasRecompra: (m['dias_recompra'] as num?)?.toInt() ?? 30,
      );

  Map<String, Object?> toMap() => {
        'nome': nome.trim().isEmpty ? 'Aviário Bom Jesus' : nome.trim(),
        'cnpj': cnpj,
        'endereco': endereco,
        'telefone': telefone,
        'logo': logo,
        'meta_mensal': metaMensal,
        'retirada_por': retiradaPor,
        'alerta_validade_dias': alertaValidadeDias,
        'taxa_debito': taxaDebito,
        'taxa_credito': taxaCredito,
        'taxa_parcelado': taxaParcelado,
        'prazo_credito_dias': prazoCreditoDias,
        'limite_desconto_vendedor': limiteDescontoVendedor,
        'dias_recompra': diasRecompra,
      };
}

class ConfigRepository extends _Base {
  ConfigRepository(super.db, super.sessao, super.agora);

  Future<EmpresaConfig> carregar() async =>
      EmpresaConfig.fromMap((await db.query('empresa_config', where: 'id = 1')).first);

  Future<void> salvar(EmpresaConfig c) async {
    sessao.exigirMaster();
    await db.update('empresa_config', c.toMap(), where: 'id = 1');
    await auditar(db, 'config', 'Atualizou as configurações da empresa');
  }

  /// Dias sem comprar para o aviso de recompra (escolha do administrador).
  Future<void> salvarDiasRecompra(int dias) async {
    sessao.exigirMaster();
    if (dias < 1 || dias > 365) throw RegraException('Informe de 1 a 365 dias.');
    await db.update('empresa_config', {'dias_recompra': dias}, where: 'id = 1');
    await auditar(db, 'config', 'Aviso de recompra: $dias dias');
  }
}

// =================================================================== PRODUTO
class ProdutoRepository extends _Base {
  ProdutoRepository(super.db, super.sessao, super.agora);

  Map<String, String> validar(Produto p) {
    final e = <String, String>{};
    final n = Validadores.texto(p.nome, campo: 'o nome do produto');
    if (n != null) e['nome'] = n;
    if (!categorias.containsKey(p.categoria)) e['categoria'] = 'Escolha uma categoria.';
    if (!formasVenda.containsKey(p.formaVenda)) e['formaVenda'] = 'Escolha a forma de venda.';
    if (p.departamento != null && !departamentos.containsKey(p.departamento)) e['departamento'] = 'Escolha um departamento.';
    if (p.precoVenda <= 0 && p.formaVenda != 'diversos') e['precoVenda'] = 'Informe o preço de venda.';
    if (p.precoCusto < 0) e['precoCusto'] = 'O custo não pode ser negativo.';
    if (p.estoqueMinimo < 0) e['estoqueMinimo'] = 'O mínimo não pode ser negativo.';
    final cb = p.codigoBarras?.trim() ?? '';
    if (cb.isNotEmpty && !RegExp(r'^[0-9]{6,14}$').hasMatch(cb)) {
      e['codigoBarras'] = 'O código de barras tem só números (8 a 14 dígitos).';
    }
    for (final (campo, valor) in [('marca', p.marca), ('localizacao', p.localizacao), ('subcategoria', p.subcategoria)]) {
      final v = Validadores.texto(valor, campo: campo, obrigatorio: false);
      if (v != null) e[campo] = v;
    }
    return e;
  }

  /// Cria o produto e registra o estoque inicial como movimentação.
  Future<Produto> inserir(Produto p, {double estoqueInicial = 0}) async {
    sessao.exigir('produtos');
    final erros = validar(p);
    if (erros.isNotEmpty) throw RegraException(erros.values.first);
    try {
      return await db.transaction((txn) async {
        final map = p.toMap()..['criado_em'] = agora().toIso8601String();
        final id = await txn.insert('produto', map);
        if (estoqueInicial > 0) {
          await movimentar(txn, id, 'inicial', estoqueInicial, custo: p.precoCusto, motivo: 'Saldo inicial');
        }
        await auditar(txn, 'produto', 'Cadastrou o produto ${p.nome}');
        return p.copyWith(id: id, quantidade: estoqueInicial);
      });
    } on DatabaseException catch (e) {
      if (e.isUniqueConstraintError()) {
        throw RegraException('Já existe um produto ativo com esse nome/forma de venda ou com esse código de barras.');
      }
      rethrow;
    }
  }

  Future<void> atualizar(Produto p) async {
    sessao.exigir('produtos');
    final erros = validar(p);
    if (erros.isNotEmpty) throw RegraException(erros.values.first);
    try {
      await db.update('produto', p.toMap(), where: 'id_produto = ?', whereArgs: [p.id]);
    } on DatabaseException catch (e) {
      if (e.isUniqueConstraintError()) {
        throw RegraException('Já existe um produto ativo com esse nome/forma de venda ou com esse código de barras.');
      }
      rethrow;
    }
  }

  Future<void> desativar(int id) async {
    sessao.exigir('produtos');
    await db.update('produto', {'ativo': 0}, where: 'id_produto = ?', whereArgs: [id]);
  }

  Future<Produto?> buscar(int id) async {
    final r = await db.query('produto', where: 'id_produto = ?', whereArgs: [id], limit: 1);
    return r.isEmpty ? null : Produto.fromMap(r.first);
  }

  Future<Produto?> porCodigoBarras(String codigo) async {
    final r = await db.query('produto',
        where: 'codigo_barras = ? AND ativo = 1', whereArgs: [codigo.trim()], limit: 1);
    return r.isEmpty ? null : Produto.fromMap(r.first);
  }

  /// Lista com filtros. [situacao]: todos | baixo | zerado | vencendo | incompleto
  Future<List<Produto>> listar({
    String texto = '',
    String? categoria,
    String? especie,
    String? formaVenda,
    String? departamento,
    String? marca,
    int? idFornecedor,
    String situacao = 'todos',
    int limite = 500,
    bool comFoto = true,
  }) async {
    final where = <String>['ativo = 1'];
    final args = <Object>[];
    if (marca != null) {
      where.add('lower(trim(marca)) = lower(trim(?))');
      args.add(marca);
    }
    if (idFornecedor != null) {
      where.add('id_fornecedor = ?');
      args.add(idFornecedor);
    }
    final t = texto.trim();
    if (t.isNotEmpty) {
      where.add("(nome LIKE ? ESCAPE '\\' OR marca LIKE ? ESCAPE '\\' OR codigo_barras = ?)");
      args..add('%${_escLike(t)}%')..add('%${_escLike(t)}%')..add(t);
    }
    if (categoria != null) {
      where.add('categoria = ?');
      args.add(categoria);
    }
    if (especie != null) {
      where.add('especie = ?');
      args.add(especie);
    }
    if (formaVenda != null) {
      where.add('forma_venda = ?');
      args.add(formaVenda);
    }
    switch (situacao) {
      case 'baixo':
        where.add('quantidade_estoque <= estoque_minimo');
      case 'zerado':
        where.add('quantidade_estoque <= 0');
      case 'vencendo':
        where.add('data_validade IS NOT NULL AND data_validade <= ?');
        args.add(Fmt.iso(agora().add(const Duration(days: 30))));
      case 'incompleto':
        where.add('cadastro_incompleto = 1');
    }
    final cols = comFoto
        ? null
        : ['id_produto', 'nome', 'categoria', 'subcategoria', 'especie', 'marca', 'forma_venda', 'codigo_barras',
           'preco_custo', 'preco_venda', 'quantidade_estoque', 'estoque_minimo', 'estoque_maximo', 'localizacao',
           'data_validade', 'cadastro_incompleto', 'ativo', 'departamento', 'id_fornecedor'];
    final r = await db.query('produto',
        columns: cols,
        where: where.join(' AND '),
        whereArgs: args,
        orderBy: 'nome COLLATE NOCASE',
        limit: departamento == null ? limite : null);
    final nomes = <int, String>{};
    if (r.any((m) => m['id_fornecedor'] != null)) {
      for (final f in await db.query('fornecedor', columns: ['id_fornecedor', 'nome', 'apelido'])) {
        final ap = f['apelido'] as String?;
        nomes[f['id_fornecedor'] as int] = (ap == null || ap.trim().isEmpty) ? f['nome'] as String : ap;
      }
    }
    var lista = [
      for (final m in r)
        Produto.fromMap({...m, if (m['id_fornecedor'] != null) 'nome_fornecedor': nomes[m['id_fornecedor']]}),
    ];
    if (departamento != null) lista = lista.where((p) => p.depto == departamento).take(limite).toList();
    return lista;
  }

  /// Marcas cadastradas (para o reajuste por marca e sugestões).
  Future<List<String>> marcas() async {
    final r = await db.rawQuery(
        "SELECT DISTINCT trim(marca) AS m FROM produto WHERE ativo = 1 AND marca IS NOT NULL AND trim(marca) <> '' ORDER BY m COLLATE NOCASE");
    return [for (final x in r) x['m'] as String];
  }

  /// Subcategorias já usadas (sugestões no cadastro).
  Future<List<String>> subcategorias() async {
    final r = await db.rawQuery(
        "SELECT DISTINCT trim(subcategoria) AS s FROM produto WHERE ativo = 1 AND subcategoria IS NOT NULL AND trim(subcategoria) <> '' ORDER BY s COLLATE NOCASE");
    return [for (final x in r) x['s'] as String];
  }

  Future<List<Produto>> estoqueBaixo() => listar(situacao: 'baixo', comFoto: false);

  Future<List<Produto>> vencendo(DateTime hoje, {int dias = 30}) async {
    final r = await db.query('produto',
        where: 'ativo = 1 AND data_validade IS NOT NULL AND data_validade <= ?',
        whereArgs: [Fmt.iso(hoje.add(Duration(days: dias)))],
        orderBy: 'data_validade');
    return r.map(Produto.fromMap).toList();
  }

  /// Movimenta o estoque dentro de uma transação. [delta] positivo = entrada.
  /// Atualiza o custo médio nas compras. Nunca deixa o estoque negativo.
  Future<double> movimentar(DatabaseExecutor ex, int idProduto, String tipo, double delta,
      {int custo = 0, String? motivo, String? origem, int? idOrigem, DateTime? quando, bool permitirNegativo = false}) async {
    final r = await ex.query('produto',
        columns: ['nome', 'quantidade_estoque', 'preco_custo'], where: 'id_produto = ?', whereArgs: [idProduto], limit: 1);
    if (r.isEmpty) throw RegraException('Produto não encontrado.');
    final atual = (r.first['quantidade_estoque'] as num).toDouble();
    var novo = double.parse((atual + delta).toStringAsFixed(3));
    if (novo < 0) {
      if (!permitirNegativo) throw EstoqueInsuficienteException(r.first['nome'] as String, atual);
      novo = 0;
    }
    final upd = <String, Object?>{'quantidade_estoque': novo};
    if (tipo == 'compra' && delta > 0 && custo > 0) {
      final custoAtual = (r.first['preco_custo'] as num).toInt();
      final medio = atual <= 0 ? custo : ((atual * custoAtual + delta * custo) / (atual + delta)).round();
      upd['preco_custo'] = medio;
      upd['cadastro_incompleto'] = 0;
    }
    await ex.update('produto', upd, where: 'id_produto = ?', whereArgs: [idProduto]);
    await ex.insert('movimento_estoque', {
      'id_produto': idProduto,
      'tipo': tipo,
      'quantidade': delta,
      'saldo': novo,
      'custo_unitario': custo,
      'motivo': motivo,
      'origem': origem,
      'id_origem': idOrigem,
      'id_usuario': sessao.idUsuario,
      'data_hora': (quando ?? agora()).toIso8601String(),
    });
    return novo;
  }

  /// Ajuste manual / perda / vencido (gerente ou master).
  Future<void> ajustar(int idProduto, String tipo, double quantidade, String motivo) async {
    sessao.exigir('estoque');
    if (!['ajuste', 'perda', 'vencido'].contains(tipo)) throw RegraException('Tipo de ajuste inválido.');
    if (motivo.trim().isEmpty) throw RegraException('Informe o motivo do ajuste.');
    if (quantidade == 0) throw RegraException('Informe uma quantidade diferente de zero.');
    final delta = tipo == 'ajuste' ? quantidade : -quantidade.abs();
    await db.transaction((txn) async {
      final p = (await txn.query('produto', columns: ['preco_custo', 'nome'], where: 'id_produto = ?', whereArgs: [idProduto])).first;
      await movimentar(txn, idProduto, tipo, delta, custo: (p['preco_custo'] as num).toInt(), motivo: motivo.trim());
      await auditar(txn, 'estoque', '${tiposMovimentoEstoque[tipo]}: ${Fmt.qtd(delta)} de ${p['nome']} ($motivo)');
    });
  }

  /// Inventário: define a quantidade contada e grava a diferença como ajuste.
  Future<void> inventariar(int idProduto, double contado) async {
    final p = await buscar(idProduto);
    if (p == null) return;
    final diff = double.parse((contado - p.quantidade).toStringAsFixed(3));
    if (diff == 0) return;
    await ajustar(idProduto, 'ajuste', diff, 'Inventário: contado ${Fmt.qtd(contado)}');
  }

  Future<List<Map<String, Object?>>> movimentacoes({int? idProduto, Periodo? periodo, int limite = 300}) {
    final where = <String>[];
    final args = <Object>[];
    if (idProduto != null) {
      where.add('m.id_produto = ?');
      args.add(idProduto);
    }
    if (periodo != null) {
      where.add('m.data_hora >= ? AND m.data_hora < ?');
      args.addAll(periodo.args);
    }
    return db.rawQuery('''
      SELECT m.*, p.nome AS produto, p.forma_venda, u.nome AS usuario
      FROM movimento_estoque m JOIN produto p ON p.id_produto = m.id_produto
      LEFT JOIN usuarios u ON u.id_usuario = m.id_usuario
      ${where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}'}
      ORDER BY m.data_hora DESC, m.id_movimento DESC LIMIT ?
    ''', [...args, limite]);
  }

  /// Reajuste de preços em massa (percentual), opcionalmente por categoria/espécie.
  Future<int> reajustar({
    required double percentual,
    String? categoria,
    String? especie,
    String? departamento,
    String? marca,
    List<int>? idProdutos,
  }) async {
    sessao.exigir('produtos');
    if (percentual == 0 || percentual.abs() > 200) throw RegraException('Informe um percentual entre -200% e 200%.');
    final where = <String>['ativo = 1'];
    final args = <Object>[];
    var ids = idProdutos;
    if (departamento != null) {
      final doDepto = (await listar(departamento: departamento, comFoto: false, limite: 100000)).map((p) => p.id!).toSet();
      ids = ids == null ? doDepto.toList() : ids.where(doDepto.contains).toList();
    }
    if (ids != null) {
      if (ids.isEmpty) return 0;
      where.add('id_produto IN (${List.filled(ids.length, '?').join(',')})');
      args.addAll(ids);
    }
    if (marca != null) {
      where.add('lower(trim(marca)) = lower(trim(?))');
      args.add(marca);
    }
    if (categoria != null) {
      where.add('categoria = ?');
      args.add(categoria);
    }
    if (especie != null) {
      where.add('especie = ?');
      args.add(especie);
    }
    final n = await db.rawUpdate(
        'UPDATE produto SET preco_venda = MAX(0, CAST(ROUND(preco_venda * (1 + ? / 100.0)) AS INTEGER)) WHERE ${where.join(' AND ')}',
        [percentual, ...args]);
    await auditar(db, 'produto', 'Reajustou $n preços em $percentual%');
    return n;
  }

  Future<Map<String, num>> resumoEstoque() async {
    final r = await db.rawQuery('''
      SELECT COUNT(*) AS itens,
             COALESCE(SUM(quantidade_estoque * preco_custo), 0) AS valor_custo,
             COALESCE(SUM(quantidade_estoque * preco_venda), 0) AS valor_venda,
             COALESCE(SUM(CASE WHEN quantidade_estoque <= estoque_minimo THEN 1 ELSE 0 END), 0) AS baixos,
             COALESCE(SUM(CASE WHEN quantidade_estoque <= 0 THEN 1 ELSE 0 END), 0) AS zerados,
             COALESCE(SUM(cadastro_incompleto), 0) AS incompletos
      FROM produto WHERE ativo = 1
    ''');
    return r.first.map((k, v) => MapEntry(k, (v as num?) ?? 0));
  }
}

// =================================================================== CLIENTE
class ClienteRepository extends _Base {
  ClienteRepository(super.db, super.sessao, super.agora);

  static final RegExp _tel = RegExp(r'^[0-9()\-+ ]{8,20}$');

  Map<String, String> validar(Cliente c) {
    final e = <String, String>{};
    final n = Validadores.texto(c.nome, campo: 'o nome do cliente');
    if (n != null) e['nome'] = n;
    final t = c.telefone?.trim() ?? '';
    if (t.isNotEmpty && !_tel.hasMatch(t)) e['telefone'] = 'Telefone inválido. Ex.: (41) 99999-0000.';
    for (final (campo, v) in [('observacao', c.observacao), ('animais', c.animais), ('endereco', c.endereco)]) {
      final x = Validadores.texto(v, campo: campo, max: Validadores.maxDescricao, obrigatorio: false);
      if (x != null) e[campo] = x;
    }
    return e;
  }

  Future<Cliente> salvar(Cliente c) async {
    sessao.exigirAtiva();
    // Cadastro rápido na venda é permitido para o caixa; edição completa exige permissão em Clientes.
    if (c.id != null) sessao.exigir('clientes');
    final e = validar(c);
    if (e.isNotEmpty) throw RegraException(e.values.first);
    if (c.id == null) {
      final id = await db.insert('cliente', c.toMap());
      return Cliente.fromMap({...c.toMap(), 'id_cliente': id});
    }
    await db.update('cliente', c.toMap(), where: 'id_cliente = ?', whereArgs: [c.id]);
    return c;
  }

  Future<void> desativar(int id) async {
    sessao.exigir('clientes');
    await db.update('cliente', {'ativo': 0}, where: 'id_cliente = ?', whereArgs: [id]);
  }

  /// LGPD: anonimiza os dados pessoais, mantendo as vendas para fins contábeis.
  Future<void> anonimizar(int id) async {
    sessao.exigirMaster();
    await db.update(
        'cliente',
        {
          'nome': 'Cliente anonimizado #$id', 'telefone': null, 'observacao': null, 'nascimento': null,
          'documento': null, 'endereco': null, 'animais': null, 'foto': null, 'consente_contato': 0, 'ativo': 0,
        },
        where: 'id_cliente = ?',
        whereArgs: [id]);
    await auditar(db, 'cliente', 'Anonimizou o cliente #$id');
  }

  Future<Cliente?> buscar(int id) async {
    final r = await db.query('cliente', where: 'id_cliente = ?', whereArgs: [id], limit: 1);
    return r.isEmpty ? null : Cliente.fromMap(r.first);
  }

  Future<List<Cliente>> listar({String filtro = '', String situacao = 'todos', int diasRecompra = 60}) async {
    final f = filtro.trim();
    final where = <String>['ativo = 1'];
    final args = <Object>[];
    if (f.isNotEmpty) {
      where.add("(nome LIKE ? ESCAPE '\\' OR telefone LIKE ? ESCAPE '\\')");
      args..add('%${_escLike(f)}%')..add('%${_escLike(f)}%');
    }
    if (situacao == 'devedores') {
      where.add("id_cliente IN (SELECT id_cliente FROM conta WHERE tipo='receber' AND status='aberta' AND id_cliente IS NOT NULL)");
    } else if (situacao == 'aniversariantes') {
      where.add("nascimento IS NOT NULL AND substr(nascimento, 6, 2) = ?");
      args.add(agora().month.toString().padLeft(2, '0'));
    } else if (situacao == 'inativos60' || situacao == 'recompra') {
      // Já comprou alguma vez, mas não compra há [diasRecompra] dias: hora de oferecer de novo.
      where.add("id_cliente IN (SELECT id_cliente FROM venda WHERE id_cliente IS NOT NULL AND status = 'concluida')");
      where.add("id_cliente NOT IN (SELECT id_cliente FROM venda WHERE id_cliente IS NOT NULL AND status = 'concluida' AND data_hora >= ?)");
      args.add(agora().subtract(Duration(days: situacao == 'recompra' ? diasRecompra : 60)).toIso8601String());
    }
    final r = await db.query('cliente',
        columns: ['id_cliente', 'nome', 'telefone', 'observacao', 'nascimento', 'documento', 'endereco', 'animais',
                  'limite_credito', 'consente_contato', 'ativo', 'criado_em'],
        where: where.join(' AND '), whereArgs: args, orderBy: 'nome COLLATE NOCASE', limit: 1000);
    return r.map(Cliente.fromMap).toList();
  }

  /// Data da última compra de cada cliente (para o aviso de recompra).
  Future<Map<int, DateTime>> ultimasCompras() async {
    final r = await db.rawQuery(
        "SELECT id_cliente, MAX(data_hora) AS u FROM venda WHERE id_cliente IS NOT NULL AND status = 'concluida' GROUP BY id_cliente");
    return {for (final x in r) x['id_cliente'] as int: DateTime.parse(x['u'] as String)};
  }

  Future<Map<String, Object?>> resumo(int id) async {
    final r = await db.rawQuery('''
      SELECT COUNT(*) AS compras, COALESCE(SUM(valor_total), 0) AS total, MAX(data_hora) AS ultima
      FROM venda WHERE id_cliente = ? AND status = 'concluida'
    ''', [id]);
    final d = await db.rawQuery('''
      SELECT COALESCE(SUM(valor - valor_pago), 0) AS devedor FROM conta
      WHERE tipo = 'receber' AND status = 'aberta' AND id_cliente = ?
    ''', [id]);
    return {...r.first, 'devedor': d.first['devedor']};
  }

  Future<List<Venda>> historico(int id) async =>
      (await db.query('venda', where: 'id_cliente = ?', whereArgs: [id], orderBy: 'data_hora DESC', limit: 100))
          .map(Venda.fromMap)
          .toList();

  Future<List<Map<String, Object?>>> produtosMaisComprados(int id) => db.rawQuery('''
      SELECT i.descricao AS nome, SUM(i.quantidade) AS qtd, SUM(i.subtotal) AS total
      FROM item_venda i JOIN venda v ON v.id_venda = i.id_venda
      WHERE v.id_cliente = ? AND v.status = 'concluida'
      GROUP BY i.descricao ORDER BY qtd DESC LIMIT 5
    ''', [id]);
}

// ================================================================ FORNECEDOR
class FornecedorRepository extends _Base {
  final ProdutoRepository produtos;
  FornecedorRepository(super.db, super.sessao, super.agora, this.produtos);

  Future<Fornecedor> salvar(Fornecedor f) async {
    sessao.exigir('fornecedores');
    final n = Validadores.texto(f.nome, campo: 'o nome do fornecedor');
    if (n != null) throw RegraException(n);
    try {
      if (f.id == null) {
        final id = await db.insert('fornecedor', {...f.toMap(), 'criado_em': agora().toIso8601String()});
        return Fornecedor.fromMap({...f.toMap(), 'id_fornecedor': id});
      }
      await db.update('fornecedor', f.toMap(), where: 'id_fornecedor = ?', whereArgs: [f.id]);
      return f;
    } on DatabaseException catch (e) {
      if (e.isUniqueConstraintError()) throw RegraException('Já existe um fornecedor ativo com esse nome.');
      rethrow;
    }
  }

  Future<void> desativar(int id) async {
    sessao.exigir('fornecedores');
    await db.update('fornecedor', {'ativo': 0}, where: 'id_fornecedor = ?', whereArgs: [id]);
  }

  Future<List<Fornecedor>> listar({String filtro = ''}) async {
    final f = filtro.trim();
    final r = await db.query('fornecedor',
        where: f.isEmpty
            ? 'ativo = 1'
            : "ativo = 1 AND (nome LIKE ? ESCAPE '\\' OR contato LIKE ? ESCAPE '\\' OR apelido LIKE ? ESCAPE '\\')",
        whereArgs: f.isEmpty ? null : ['%${_escLike(f)}%', '%${_escLike(f)}%', '%${_escLike(f)}%'],
        orderBy: "COALESCE(NULLIF(trim(apelido), ''), nome) COLLATE NOCASE");
    return r.map(Fornecedor.fromMap).toList();
  }

  Future<Map<String, Object?>> resumo(int id) async {
    final r = await db.rawQuery('''
      SELECT COUNT(*) AS pagamentos, COALESCE(SUM(valor), 0) AS total, MAX(data_hora) AS ultimo
      FROM movimento_caixa WHERE tipo = 'saida' AND id_fornecedor = ?
    ''', [id]);
    final c = await db.rawQuery('''
      SELECT COALESCE(SUM(valor - valor_pago), 0) AS aberto FROM conta
      WHERE tipo = 'pagar' AND status = 'aberta' AND id_fornecedor = ?
    ''', [id]);
    final e = await db.rawQuery('SELECT COUNT(*) AS entradas FROM entrada_mercadoria WHERE id_fornecedor = ?', [id]);
    return {...r.first, ...c.first, ...e.first};
  }

  Future<List<Map<String, Object?>>> historicoPrecos(int idProduto) => db.rawQuery('''
      SELECT e.data_hora, f.nome AS fornecedor, i.custo_unitario, i.quantidade
      FROM entrada_item i JOIN entrada_mercadoria e ON e.id_entrada = i.id_entrada
      LEFT JOIN fornecedor f ON f.id_fornecedor = e.id_fornecedor
      WHERE i.id_produto = ? ORDER BY e.data_hora DESC LIMIT 50
    ''', [idProduto]);

  Future<List<Map<String, Object?>>> entradas({int? idFornecedor, int limite = 100}) => db.rawQuery('''
      SELECT e.*, f.nome AS fornecedor,
        (SELECT COUNT(*) FROM entrada_item i WHERE i.id_entrada = e.id_entrada) AS itens
      FROM entrada_mercadoria e LEFT JOIN fornecedor f ON f.id_fornecedor = e.id_fornecedor
      ${idFornecedor == null ? '' : 'WHERE e.id_fornecedor = ?'}
      ORDER BY e.data_hora DESC LIMIT ?
    ''', [if (idFornecedor != null) idFornecedor, limite]);

  /// Entrada de mercadoria: aumenta o estoque, atualiza o custo médio e gera
  /// a conta a pagar (parcelada) ou a saída de caixa (pago na hora).
  Future<int> registrarEntrada({
    required int? idFornecedor,
    required List<({int idProduto, double quantidade, int custoUnitario, DateTime? validade})> itens,
    int frete = 0,
    String? documento,
    String? observacao,
    required bool pagoAgora,
    String formaPagamento = 'dinheiro',
    int parcelas = 1,
    int intervaloDias = 30,
    DateTime? primeiroVencimento,
  }) async {
    sessao.exigir('fornecedores');
    if (itens.isEmpty) throw RegraException('Adicione pelo menos um produto à entrada.');
    if (itens.any((i) => i.quantidade <= 0 || i.custoUnitario < 0)) {
      throw RegraException('Quantidade e custo devem ser maiores que zero.');
    }
    if (parcelas < 1 || parcelas > 24) throw RegraException('Parcelas entre 1 e 24.');
    final totalItens = itens.fold<int>(0, (s, i) => s + (i.quantidade * i.custoUnitario).round());
    final total = totalItens + frete;
    final qtdTotal = itens.fold<double>(0, (s, i) => s + i.quantidade);
    final quando = agora();
    return db.transaction((txn) async {
      String nomeF = 'Fornecedor';
      if (idFornecedor != null) {
        final f = await txn.query('fornecedor', columns: ['nome'], where: 'id_fornecedor = ?', whereArgs: [idFornecedor]);
        if (f.isNotEmpty) nomeF = f.first['nome'] as String;
      }
      final id = await txn.insert('entrada_mercadoria', {
        'id_fornecedor': idFornecedor,
        'data_hora': quando.toIso8601String(),
        'valor_total': total,
        'frete': frete,
        'documento': documento,
        'observacao': observacao,
        'id_usuario': sessao.idUsuario,
      });
      for (final i in itens) {
        // Frete rateado pela quantidade no custo unitário.
        final rateio = qtdTotal == 0 ? 0 : (frete * (i.quantidade / qtdTotal) / i.quantidade).round();
        final custo = i.custoUnitario + rateio;
        await txn.insert('entrada_item', {
          'id_entrada': id,
          'id_produto': i.idProduto,
          'quantidade': i.quantidade,
          'custo_unitario': custo,
          'validade': i.validade == null ? null : Fmt.iso(i.validade!),
        });
        await produtos.movimentar(txn, i.idProduto, 'compra', i.quantidade,
            custo: custo, motivo: 'Entrada #$id', origem: 'entrada', idOrigem: id);
        if (i.validade != null) {
          await txn.update('produto', {'data_validade': Fmt.iso(i.validade!)},
              where: 'id_produto = ?', whereArgs: [i.idProduto]);
        }
      }
      if (total > 0) {
        if (pagoAgora) {
          await txn.insert('movimento_caixa', {
            'tipo': 'saida',
            'valor': total,
            'descricao': 'Compra de mercadoria — $nomeF',
            'forma_pagamento': formaPagamento,
            'destino': 'fornecedor',
            'data_hora': quando.toIso8601String(),
            'id_fornecedor': idFornecedor,
            'id_usuario': sessao.idUsuario,
          });
        } else {
          final base = total ~/ parcelas;
          final venc0 = primeiroVencimento ?? quando.add(Duration(days: intervaloDias));
          for (var p = 0; p < parcelas; p++) {
            final valor = p == parcelas - 1 ? total - base * (parcelas - 1) : base;
            await txn.insert('conta', {
              'tipo': 'pagar',
              'descricao': 'Compra — $nomeF (entrada #$id)',
              'id_fornecedor': idFornecedor,
              'destino': 'fornecedor',
              'valor': valor,
              'vencimento': Fmt.iso(venc0.add(Duration(days: intervaloDias * p))),
              'parcela': parcelas > 1 ? '${p + 1}/$parcelas' : null,
              'forma_prevista': formaPagamento,
              'origem': 'entrada',
              'id_origem': id,
              'criado_em': quando.toIso8601String(),
            });
          }
        }
      }
      await auditar(txn, 'compra', 'Entrada #$id de $nomeF: ${Fmt.moeda(total)}');
      return id;
    });
  }
}
